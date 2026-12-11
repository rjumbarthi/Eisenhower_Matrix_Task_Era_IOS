-- Tests for 025_rp_retired_into_xp.sql. Ends with an exception, so every write
-- is rolled back. Expected: ERROR "ALL 025 CHECKS PASSED".
do $$
declare
  u  uuid := gen_random_uuid();
  x0 bigint;
begin
  insert into auth.users (id, aud, role, email, created_at, updated_at)
  values (u, 'authenticated', 'authenticated', u || '@test.invalid', now() - interval '30 days', now());

  -- A challenge payout lands in XP 1:1, as 'bonus', outside the skill bars.
  perform private.rp_credit(u, 'tasks', date '2026-12-07', 'tasks_w3', 5, 3);
  if (select total_xp from public.user_xp where user_id = u) <> 5
     or (select count(*) from public.xp_ledger where user_id = u and event = 'bonus') <> 1 then
    raise exception 'FAIL challenge not mirrored to XP';
  end if;
  if exists (select 1 from public.user_skill_xp where user_id = u) then
    raise exception 'FAIL bonus counted in skills';
  end if;

  -- Re-paying the same tier is a no-op; the next tier pays only the difference.
  perform private.rp_credit(u, 'tasks', date '2026-12-07', 'tasks_w3', 5, 3);
  perform private.rp_credit(u, 'tasks', date '2026-12-07', 'tasks_w5', 10, 5);
  select total_xp into x0 from public.user_xp where user_id = u;
  if x0 <> 10 then raise exception 'FAIL tier difference: % XP', x0; end if;

  -- Negative RP rows (corrections, conversion) never touch XP.
  perform private.rp_adjust(u, -3, 'Test correction.', 'T025-1');
  if (select total_xp from public.user_xp where user_id = u) <> x0 then
    raise exception 'FAIL negative RP row changed XP';
  end if;

  raise exception 'ALL 025 CHECKS PASSED';
end $$;
