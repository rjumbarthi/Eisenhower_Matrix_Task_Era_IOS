-- 032: only Pro earns Coins; a lapsed Pro keeps (but stops growing) the balance.
-- Rolls back. Expected: ERROR "ALL 032 CHECKS PASSED".
do $$
declare
  f uuid := gen_random_uuid(); b uuid := gen_random_uuid(); p uuid := gen_random_uuid();
  focus jsonb := jsonb_build_object('completed', true, 'duration_seconds', 600);
  bal int;
begin
  insert into auth.users (id, email, created_at) values
    (f, f || '@test.invalid', now() - interval '30 days'),
    (b, b || '@test.invalid', now() - interval '30 days'),
    (p, p || '@test.invalid', now() - interval '30 days');
  insert into public.pro_entitlements (user_id, is_pro, plan, status)
  values (b, true, 'basic', 'active'), (p, true, 'pro', 'active');

  perform private.xp_evaluate(row(f, 'fs1', 'focus_sessions', focus, 0, false, 0, now())::public.sync_items, true);
  perform private.xp_evaluate(row(b, 'fs1', 'focus_sessions', focus, 0, false, 0, now())::public.sync_items, true);
  perform private.xp_evaluate(row(p, 'fs1', 'focus_sessions', focus, 0, false, 0, now())::public.sync_items, true);
  if exists (select 1 from public.xp_ledger where user_id in (f, b)) then raise exception 'FAIL free/basic earned'; end if;
  select total_xp into bal from public.user_xp where user_id = p;
  if coalesce(bal, 0) <= 0 then raise exception 'FAIL pro earned nothing'; end if;

  -- Pro lapses: balance kept, no new Coins.
  update public.pro_entitlements set status = 'expired', is_pro = false where user_id = p;
  perform private.xp_evaluate(row(p, 'fs2', 'focus_sessions', focus, 0, false, 0, now())::public.sync_items, true);
  if (select total_xp from public.user_xp where user_id = p) <> bal then raise exception 'FAIL lapsed balance changed'; end if;

  -- Challenge bonus refused for non-Pro.
  perform private.rp_credit(b, 'tasks', current_date, 'r', 50, 1);
  if exists (select 1 from public.rp_ledger where user_id = b) then raise exception 'FAIL basic got challenge bonus'; end if;
  raise exception 'ALL 032 CHECKS PASSED';
end $$;
