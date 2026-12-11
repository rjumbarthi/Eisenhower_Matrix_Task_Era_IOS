-- 028: close scoring gaps G5 and G6 (rpg-scoring-design.md, step C2).
-- * G5 habit check-ins pay Coins only when the server first sees them within
--   [log day - 1 h, log day + 2 days] (sync_items.first_seen_at, server clock),
--   the same window 017 already applies to challenge bonuses.
-- * G6 a goal pays only if the server first saw it at least 24 h earlier, and
--   at most one goal pays a day (daily_cap 100 = one 100-Coin goal).
--   ponytail: a goal created and completed offline, then synced at once, is
--   refused; it pays if it re-syncs (any edit) after 24 h.
-- Everything else in xp_evaluate is unchanged from 016.
--
-- Rollback: re-run the xp_evaluate body from 016;
--           update public.xp_rules set daily_cap = null where rule_id = 'goal_complete';

update public.xp_rules set daily_cap = 100 where rule_id = 'goal_complete';

create or replace function private.xp_evaluate(s public.sync_items, p_capped boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare d jsonb := s.data;
begin
  if s.deleted then return; end if;
  if s.kind = 'tasks' and (d->>'is_done') in ('1', 'true') then
    perform private.xp_award(s.user_id, 'task_done', 'task_done_q' || coalesce(d->>'quadrant', '0'), s.uid, 1, p_capped);
  elsif s.kind = 'habit_logs' and coalesce(d->>'is_skipped', '0') not in ('1', 'true') then
    if s.first_seen_at not between to_timestamp((d->>'log_date')::bigint) - interval '1 hour'
                               and to_timestamp((d->>'log_date')::bigint) + interval '2 days' then
      return;
    end if;
    perform private.xp_award(s.user_id, 'habit_checkin',
      coalesce((private.habit_category(s.user_id, d->>'habit_id')).xp_rule_id, 'habit_checkin'), s.uid, 1, p_capped);
  elsif s.kind = 'focus_sessions' and (d->>'completed') in ('1', 'true') then
    perform private.xp_award(s.user_id, 'focus', 'focus_minute', s.uid,
      least(coalesce((d->>'duration_seconds')::numeric, 0)::int / 60, 60), p_capped);
  elsif s.kind = 'goals' and coalesce((d->>'progress_pct')::numeric, 0) >= 1 then
    if s.first_seen_at > now() - interval '24 hours' then return; end if;
    perform private.xp_award(s.user_id, 'goal_complete', 'goal_complete', s.uid, 1, p_capped);
  end if;
exception when others then
  raise warning 'xp_evaluate skipped % %: %', s.kind, s.uid, sqlerrm;  -- never block sync
end $$;
