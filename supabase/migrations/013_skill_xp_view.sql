-- 013_skill_xp_view.sql — Phase 6: life skills derived from the XP ledger.
-- No new writes or tables: each XP rule maps to one skill, so skills can
-- never disagree with total XP. security_invoker → xp_ledger RLS applies
-- (users see only their own rows).
--
-- Rollback: drop view public.user_skill_xp;

create view public.user_skill_xp with (security_invoker = true) as
select user_id,
       case rule_id
         when 'task_done_q2'  then 'planning'      -- important, not urgent
         when 'habit_checkin' then 'consistency'
         when 'focus_minute'  then 'focus'
         when 'goal_complete' then 'achievement'
         else 'execution'                          -- every other task_done
       end as skill,
       sum(points)::bigint as xp
  from public.xp_ledger
 group by 1, 2;

revoke all on public.user_skill_xp from anon, authenticated;
grant select on public.user_skill_xp to authenticated;
