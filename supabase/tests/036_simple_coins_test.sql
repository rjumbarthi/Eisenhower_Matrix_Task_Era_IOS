-- 036: tasks and habits pay 5; nothing else pays. Rolls back. Expected: ERROR "ALL 036 CHECKS PASSED".
do $$
declare u uuid := gen_random_uuid(); n int; pts int;
begin
  insert into auth.users (id, email, created_at) values (u, u || '@test.invalid', now() - interval '30 days');
  insert into public.pro_entitlements (user_id, is_pro, plan, status) values (u, true, 'pro', 'active');
  if exists (select 1 from public.xp_rules where active and event in ('task_done','habit_checkin') and points <> 5) then
    raise exception 'FAIL rates'; end if;
  perform private.xp_award(u, 'task_done', 'task_done_q1', 't1', 1, true);
  perform private.xp_award(u, 'habit_checkin', 'habit_run', 'h1', 1, true);
  perform private.xp_award(u, 'focus', 'focus_minute', 'f1', 25, true);
  perform private.xp_award(u, 'goal_complete', 'goal_complete', 'g1', 1, true);
  select count(*), coalesce(sum(points), 0) into n, pts from public.xp_ledger where user_id = u;
  if n <> 2 or pts <> 10 then raise exception 'FAIL % rows % coins', n, pts; end if;
  if exists (select 1 from pg_trigger where tgrelid = 'public.sync_items'::regclass
              and tgname in ('rp_award','rp_challenge') and tgenabled <> 'D') then raise exception 'FAIL bonuses on'; end if;
  raise exception 'ALL 036 CHECKS PASSED';
end $$;
