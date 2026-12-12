-- 036: simple Coins (owner, 2026-12-12): finish a task or a habit, get 5 Coins; redeem them.
-- Focus minutes, goals, streak milestones and weekly challenges no longer pay. The 350/month
-- cap (035), Coin bank, leaderboard and marketplace are unchanged. Past Coins are kept.
-- Rollback: restore 011/016 xp_rules points, set focus_minute/goal_complete active, and
--   enable triggers rp_award and rp_challenge on public.sync_items.
update public.xp_rules set points = 5, updated_at = now() where event in ('task_done', 'habit_checkin');
update public.xp_rules set active = false, updated_at = now() where event in ('focus', 'goal_complete');
alter table public.sync_items disable trigger rp_award;
alter table public.sync_items disable trigger rp_challenge;
