-- 033: Coin bank + leaderboard. Rolls back. Expected: ERROR "ALL 033 CHECKS PASSED".
do $$
declare
  a uuid := gen_random_uuid();  -- Pro, reaches the cap today
  b uuid := gen_random_uuid();  -- Pro, below the cap today
  c uuid := gen_random_uuid();  -- Basic
  yday timestamptz := date_trunc('day', now()) - interval '12 hours';
  real_unused int; before_bal int; st jsonb; r jsonb; n int; lt bigint;
begin
  insert into auth.users (id, email, created_at)
  select u, u || '@test.invalid', now() - interval '30 days' from unnest(array[a, b, c]) u;
  insert into public.pro_entitlements (user_id, is_pro, plan, status) values
    (a, true, 'pro', 'active'), (b, true, 'pro', 'active'), (c, true, 'basic', 'active');

  -- Production seeds yesterday as finalised-empty ("starts from today"); let this test count it.
  delete from public.coin_bank_days;
  insert into public.coin_bank_days values ((now() at time zone 'utc')::date - 2, 0, 0);
  -- Unused Coins of OTHER real users yesterday (the roll will include them).
  select coalesce(sum(greatest(300 - e, 0)), 0) into real_unused from (
    select user_id, sum(points)::int e from public.xp_ledger
     where event in ('task_done','habit_checkin','focus','goal_complete')
       and (awarded_at at time zone 'utc')::date = (now() at time zone 'utc')::date - 1
       and user_id not in (a, b) group by user_id having sum(points) > 0) x;
  -- Yesterday: a earned 300 (unused 0), b earned 100 (unused 200).
  insert into public.xp_ledger (user_id, event, rule_id, source_uid, points, awarded_at) values
    (a, 'focus', 'focus_minute', 'y-a', 300, yday), (b, 'focus', 'focus_minute', 'y-b', 100, yday);
  -- Today: a at the cap (300), b below it (285).
  insert into public.xp_ledger (user_id, event, rule_id, source_uid, points, awarded_at) values
    (a, 'focus', 'focus_minute', 't-a', 240, now()), (a, 'task_done', 'task_done_q2', 't-a2', 60, now()),
    (b, 'focus', 'focus_minute', 't-b', 240, now()), (b, 'task_done', 'task_done_q2', 't-b2', 45, now());

  -- 1. the overall cap trims earning: a is full, b gets only 15 more
  perform private.xp_award(a, 'task_done', 'task_done_q2', 'cap-a', 1, true);
  if exists (select 1 from public.xp_ledger where user_id = a and source_uid = 'cap-a') then raise exception 'FAIL cap not enforced'; end if;
  perform private.xp_award(b, 'task_done', 'task_done_q2', 'cap-b', 1, true);
  if (select points from public.xp_ledger where user_id = b and source_uid = 'cap-b') <> 15 then raise exception 'FAIL b not paid 15'; end if;

  -- 2. the bank gets yesterday's unused Coins (b contributed 200, a nothing)
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  st := public.coin_bank_status();
  if (select unused from public.coin_bank_days where day = (now() at time zone 'utc')::date - 1) <> real_unused + 200 then
    raise exception 'FAIL bank contribution %', st; end if;
  before_bal := (st->>'balance')::int;

  -- 3. b has now hit the cap too, so b can claim; c (Basic) cannot
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  begin perform public.claim_coin_bank(); raise exception 'FAIL basic claimed';
  exception when raise_exception then if sqlerrm <> 'pro_required' then raise; end if; end;

  -- 4. a claims 50 (limit), cannot claim twice
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  r := public.claim_coin_bank();
  if (r->>'claimed')::int <> 50 then raise exception 'FAIL claimed %', r; end if;
  if (r->>'balance')::int <> before_bal - 50 then raise exception 'FAIL balance after claim %', r; end if;
  select lifetime_xp into lt from public.user_xp where user_id = a;
  if lt <> 300 + 300 + 50 then raise exception 'FAIL lifetime % (claims count as earned)', lt; end if;
  begin perform public.claim_coin_bank(); raise exception 'FAIL claimed twice';
  exception when raise_exception then if sqlerrm <> 'daily_claim_limit' then raise; end if; end;
  -- claims do not count toward a skill
  if exists (select 1 from public.user_skill_xp where user_id = a and xp = 50) then raise exception 'FAIL claim in skills'; end if;

  -- 5. below the cap you cannot claim: reset b's day to 100
  delete from public.xp_ledger where user_id = b and source_uid in ('t-b2', 'cap-b');
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  begin perform public.claim_coin_bank(); raise exception 'FAIL claimed below cap';
  exception when raise_exception then if sqlerrm <> 'cap_not_reached' then raise; end if; end;

  -- 6. leaderboard: opt-in only, Pro only, a ahead of b
  perform public.set_leaderboard(true);                                  -- b opts in
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  perform public.set_leaderboard(true);
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  perform public.set_leaderboard(true);                                   -- Basic: opted in but not shown
  select count(*) into n from public.leaderboard_week();
  if n <> 2 then raise exception 'FAIL leaderboard rows %', n; end if;
  if (select coins from public.leaderboard_week() order by rank limit 1) < 350 then
    raise exception 'FAIL leaderboard order/values'; end if;
  raise exception 'ALL 033 CHECKS PASSED';
end $$;
