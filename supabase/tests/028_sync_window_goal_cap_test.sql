-- 028: late habit check-ins and fresh / repeated goals don't pay.
-- Rolls back. Expected: ERROR "ALL 028 CHECKS PASSED".
do $$
declare
  u uuid := gen_random_uuid();
  today bigint := extract(epoch from date_trunc('day', now()))::bigint;
  n int;
  pts bigint;
begin
  insert into auth.users (id, email, created_at) values (u, u || '@test.invalid', now() - interval '30 days');
  insert into public.pro_entitlements (user_id, is_pro, plan, status) values (u, true, 'pro', 'active'); -- 032: only Pro earns

  -- habit logged for today, first seen now → pays
  perform private.xp_evaluate(row(u, 'h-today', 'habit_logs',
    jsonb_build_object('habit_id', 'x', 'log_date', today), 0, false, 0, now())::public.sync_items, true);
  -- habit back-dated 5 days, first seen now → refused
  perform private.xp_evaluate(row(u, 'h-late', 'habit_logs',
    jsonb_build_object('habit_id', 'x', 'log_date', today - 5 * 86400), 0, false, 0, now())::public.sync_items, true);
  select count(*) into n from public.xp_ledger where user_id = u and event = 'habit_checkin';
  if n <> 1 then raise exception 'FAIL habit window: % rows', n; end if;
  if not exists (select 1 from public.xp_ledger where user_id = u and source_uid = 'h-today') then
    raise exception 'FAIL habit today did not pay';
  end if;

  -- goal first seen now → refused (younger than 24 h)
  perform private.xp_evaluate(row(u, 'g-new', 'goals',
    jsonb_build_object('progress_pct', 1), 0, false, 0, now())::public.sync_items, true);
  -- goal first seen 2 days ago → 100
  perform private.xp_evaluate(row(u, 'g-old1', 'goals',
    jsonb_build_object('progress_pct', 1), 0, false, 0, now() - interval '2 days')::public.sync_items, true);
  -- second old goal the same day → capped to 0
  perform private.xp_evaluate(row(u, 'g-old2', 'goals',
    jsonb_build_object('progress_pct', 1), 0, false, 0, now() - interval '2 days')::public.sync_items, true);
  select count(*), coalesce(sum(points), 0) into n, pts
    from public.xp_ledger where user_id = u and event = 'goal_complete';
  if n <> 1 or pts <> 100 then
    raise exception 'FAIL goal: % rows, % coins', n, pts;
  end if;
  if not exists (select 1 from public.xp_ledger where user_id = u and source_uid = 'g-old1') then
    raise exception 'FAIL old goal did not pay';
  end if;

  raise exception 'ALL 028 CHECKS PASSED';
end $$;
