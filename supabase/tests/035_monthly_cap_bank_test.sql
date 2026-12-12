-- 035: 350/month cap, monthly bank roll, claims, leaderboard. Rolls back.
-- Expected: ERROR "ALL 035 CHECKS PASSED". (Replaces the 033 test, which assumed a daily cap.)
do $$
declare
  a uuid := gen_random_uuid();  -- Pro, at the monthly cap
  b uuid := gen_random_uuid();  -- Pro, below it
  c uuid := gen_random_uuid();  -- Basic
  z uuid := gen_random_uuid();  -- Pro who earned nothing (037: contributes all 350)
  g uuid := gen_random_uuid();  -- Pro that ended before last month (contributes nothing)
  m0 timestamptz := date_trunc('month', now());
  lastm timestamptz := date_trunc('month', now()) - interval '5 days';
  real_unused int; before_bal int; st jsonb; r jsonb; n int; lt bigint;
begin
  insert into auth.users (id, email, created_at)
  select u, u || '@test.invalid', now() - interval '90 days' from unnest(array[a, b, c, z, g]) u;
  insert into public.pro_entitlements (user_id, is_pro, plan, status, created_at, current_period_end) values
    (a, true, 'pro', 'active', now() - interval '90 days', null),
    (b, true, 'pro', 'active', now() - interval '90 days', null),
    (c, true, 'basic', 'active', now() - interval '90 days', null),
    (z, true, 'pro', 'active', now() - interval '90 days', null),
    (g, false, 'pro', 'expired', now() - interval '200 days', date_trunc('month', lastm) - interval '1 day');

  -- Production seeds the bank as already rolled up; let this test count last month.
  delete from public.coin_bank_days;
  insert into public.coin_bank_days values ((date_trunc('month', lastm) - interval '1 month')::date, 0, 0);
  select coalesce(sum(greatest(350 - coalesce(x.e, 0), 0)), 0) into real_unused
    from public.pro_entitlements p
    left join (select user_id, sum(points)::int e from public.xp_ledger
                where event in ('task_done','habit_checkin','focus','goal_complete')
                  and awarded_at >= date_trunc('month', lastm) and awarded_at < m0
                group by user_id) x on x.user_id = p.user_id
   where p.user_id not in (a, b, c, z, g) and p.plan = 'pro' and p.status not in ('refunded','revoked')
     and p.created_at < m0 and (p.current_period_end is null or p.current_period_end >= date_trunc('month', lastm));
  -- Last month: a earned 350 (unused 0), b earned 100 (unused 250).
  insert into public.xp_ledger (user_id, event, rule_id, source_uid, points, awarded_at) values
    (a, 'focus', 'focus_minute', 'l-a', 350, lastm), (b, 'focus', 'focus_minute', 'l-b', 100, lastm);
  -- This month: a at the cap (350), b below it (300).
  insert into public.xp_ledger (user_id, event, rule_id, source_uid, points, awarded_at) values
    (a, 'focus', 'focus_minute', 't-a', 300, now()), (a, 'task_done', 'task_done_q2', 't-a2', 50, now()),
    (b, 'focus', 'focus_minute', 't-b', 300, now());

  -- 1. the monthly cap trims earning: a is full, b gets a 5-point task
  perform private.xp_award(a, 'task_done', 'task_done_q2', 'cap-a', 1, true);
  if exists (select 1 from public.xp_ledger where user_id = a and source_uid = 'cap-a') then raise exception 'FAIL cap not enforced'; end if;
  perform private.xp_award(b, 'task_done', 'task_done_q2', 'cap-b', 1, true);
  if (select points from public.xp_ledger where user_id = b and source_uid = 'cap-b') <> 5 then raise exception 'FAIL b not paid 5'; end if;
  -- 1b. 2 left: a 5-point award is trimmed to what remains
  insert into public.xp_ledger (user_id, event, rule_id, source_uid, points) values (b, 'focus', 'focus_minute', 'fill-b', 43);
  perform private.xp_award(b, 'task_done', 'task_done_q2', 'cap-b2', 1, true);
  if (select points from public.xp_ledger where user_id = b and source_uid = 'cap-b2') <> 2 then raise exception 'FAIL b trim'; end if;

  -- 2. last month's unused Coins reach the bank once (b gave 250, a nothing, z all 350)
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  st := public.coin_bank_status();
  if (select unused from public.coin_bank_days where day = date_trunc('month', lastm)::date) <> real_unused + 250 + 350 then
    raise exception 'FAIL bank contribution %', st; end if;
  perform public.coin_bank_status();   -- second call must not double count
  before_bal := (public.coin_bank_status()->>'balance')::int;
  if before_bal <> real_unused + 250 + 350 then raise exception 'FAIL double count %', before_bal; end if;

  -- 3. Basic cannot claim
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  begin perform public.claim_coin_bank(); raise exception 'FAIL basic claimed';
  exception when raise_exception then if sqlerrm <> 'pro_required' then raise; end if; end;

  -- 4. a (at the cap) claims the whole bank (038: no limit), then it is empty; claims count as earned but not as skill
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  r := public.claim_coin_bank();
  if (r->>'claimed')::int <> before_bal then raise exception 'FAIL claimed %', r; end if;
  if (public.coin_bank_status()->>'balance')::int <> 0 then raise exception 'FAIL balance after claim %', r; end if;
  select lifetime_xp into lt from public.user_xp where user_id = a;
  if lt <> 350 + 350 + before_bal then raise exception 'FAIL lifetime % (claims count as earned)', lt; end if;
  begin perform public.claim_coin_bank(); raise exception 'FAIL claimed twice';
  exception when raise_exception then if sqlerrm <> 'bank_empty' then raise; end if; end;
  if (select sum(xp) from public.user_skill_xp where user_id = a) <> 700 then raise exception 'FAIL claim in skills'; end if;

  -- 5. a claim does not eat the monthly cap
  if (public.coin_bank_status()->>'earned_month')::int <> 350 then raise exception 'FAIL claim counted as activity'; end if;

  -- 6. below the cap you cannot claim
  delete from public.xp_ledger where user_id = b and source_uid in ('cap-b', 'cap-b2', 'fill-b');
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  begin perform public.claim_coin_bank(); raise exception 'FAIL claimed below cap';
  exception when raise_exception then if sqlerrm <> 'cap_not_reached' then raise; end if; end;

  -- 7. leaderboard: opt-in only, Pro only, a ahead
  perform public.set_leaderboard(true);
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  perform public.set_leaderboard(true);
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  perform public.set_leaderboard(true);
  select count(*) into n from public.leaderboard_week();
  if n <> 2 then raise exception 'FAIL leaderboard rows %', n; end if;
  if (select coins from public.leaderboard_week() order by rank limit 1) < 350 then raise exception 'FAIL leaderboard values'; end if;
  raise exception 'ALL 035 CHECKS PASSED';
end $$;
