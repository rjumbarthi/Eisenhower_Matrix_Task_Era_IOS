-- 029: task Coins by size, minimum age, daily counts and 24 h reversal
-- (rpg-scoring-design.md §1, step C3; gaps G1–G3).
-- * Size comes from the task's own time estimate (time_allocated_min):
--     quick ≤15 min → 5 · normal 16–60 or unset → 10 · difficult 61–180 → 20 · major >180 → 35
--   times the quadrant: Q2 ×1.2, Q3 ×0.8, Q4 ×0.5, Q1/none ×1 (rounded).
-- * Minimum time between created_at and done_at: normal 10 min, difficult 1 h,
--   major 3 h. Per day at most 10 quick, 8 normal, 3 difficult, 1 major. The
--   200/day task cap still applies on top.
--   ponytail: created_at/done_at come from the device (as 017 already trusts);
--   the per-size counts and the cap bound what forging them can earn.
-- * Unticking within 24 h of the award writes a negative 'reversal' row (never
--   more than the current balance). Ticking again pays again under a new key
--   uid:<n>, so recurring tasks (same row, ticked again) keep working.
-- * rule_id stays task_done_q<quadrant> so the skills view (Q2 = planning)
--   is unchanged; those rules' points are no longer used for tasks.
-- * xp_ledger.details records {tier} for tasks.
--
-- Rollback: re-run 028's xp_evaluate; drop function private.task_coins(public.sync_items, boolean);
--   re-create 011's 6-argument xp_award; alter table public.xp_ledger drop column details;
--   restore 023's points-sign check (after removing 'reversal' rows).

alter table public.xp_ledger add column details jsonb;

alter table public.xp_ledger drop constraint xp_ledger_points_sign,
  add constraint xp_ledger_points_sign
    check (points > 0 or (points < 0 and event in ('redeem', 'adjust', 'reversal')));

drop function private.xp_award(uuid, text, text, text, integer, boolean);
create function private.xp_award(p_user uuid, p_event text, p_rule text, p_uid text, p_units int,
                                 p_capped boolean, p_points int default null, p_details jsonb default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  r    public.xp_rules;
  pts  int;
  used int;
  used_all int;
begin
  if not private.has_pro(p_user) then return; end if; -- 032: only Pro earns
  select * into r from public.xp_rules where rule_id = p_rule and active and event = p_event;
  if not found then return; end if;
  pts := coalesce(p_points, r.points * greatest(p_units, 0));
  if pts <= 0 then return; end if;
  if p_capped then
    if r.daily_cap is not null then
      select coalesce(sum(points), 0) into used from public.xp_ledger
       where user_id = p_user and event = p_event and awarded_at >= date_trunc('day', now());
      pts := least(pts, r.daily_cap - used);
    end if;
    -- 035: overall monthly cap across all activity
    select coalesce(sum(points), 0) into used_all from public.xp_ledger
     where user_id = p_user and awarded_at >= date_trunc('month', now())
       and event in ('task_done', 'habit_checkin', 'focus', 'goal_complete');
    pts := least(pts, private.coin_month_cap() - used_all);
    if pts <= 0 then return; end if;
  end if;
  insert into public.xp_ledger (user_id, event, rule_id, source_uid, points, details)
  values (p_user, p_event, p_rule, p_uid, pts, p_details)
  on conflict (user_id, event, source_uid) do nothing;
  if found then
    insert into public.user_xp (user_id, total_xp) values (p_user, pts)
    on conflict (user_id) do update
      set total_xp = public.user_xp.total_xp + excluded.total_xp, updated_at = now();
  end if;
end $$;
revoke all on function private.xp_award(uuid, text, text, text, int, boolean, int, jsonb) from public, anon, authenticated;

create function private.task_coins(s public.sync_items, p_capped boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  d      jsonb := s.data;
  mins   int   := nullif(d->>'time_allocated_min', '')::int;
  q      int   := coalesce(nullif(d->>'quadrant', '')::int, 0);
  paid   int;
  undone int;
  v_size text;
  base   int;
  min_age int;
  per_day int;
  done_ts bigint;
  last   public.xp_ledger;
  back   bigint;
begin
  select count(*) filter (where event = 'task_done'), count(*) filter (where event = 'reversal')
    into paid, undone from public.xp_ledger
   where user_id = s.user_id and event in ('task_done', 'reversal')
     and (source_uid = s.uid or source_uid like s.uid || ':%');

  if (d->>'is_done') in ('1', 'true') then
    if paid > undone then return; end if;              -- already paid, not taken back
    v_size := case when mins is null then 'normal' when mins <= 15 then 'quick'
               when mins <= 60 then 'normal' when mins <= 180 then 'difficult' else 'major' end;
    select t.base, t.min_age, t.per_day into base, min_age, per_day
      from (values ('quick', 5, 0, 10), ('normal', 10, 600, 8),
                   ('difficult', 20, 3600, 3), ('major', 35, 10800, 1)) t(sz, base, min_age, per_day)
     where t.sz = v_size;
    done_ts := coalesce((d->>'done_at')::bigint, extract(epoch from now())::bigint);
    if done_ts - coalesce((d->>'created_at')::bigint, done_ts) < min_age then return; end if;
    if (select count(*) from public.xp_ledger
         where user_id = s.user_id and event = 'task_done' and details->>'tier' = v_size
           and awarded_at >= date_trunc('day', now())) >= per_day then
      return;
    end if;
    perform private.xp_award(s.user_id, 'task_done', 'task_done_q' || q,
      s.uid || case when paid = 0 then '' else ':' || paid end, 1, p_capped,
      round(base * case q when 2 then 1.2 when 3 then 0.8 when 4 then 0.5 else 1.0 end)::int,
      jsonb_build_object('tier', v_size));
  else
    if paid <= undone then return; end if;              -- nothing standing to take back
    select * into last from public.xp_ledger
     where user_id = s.user_id and event = 'task_done'
       and (source_uid = s.uid or source_uid like s.uid || ':%')
     order by id desc limit 1;
    if last.awarded_at < now() - interval '24 hours' then return; end if;
    select least(last.points, coalesce(max(total_xp), 0)) into back
      from public.user_xp where user_id = s.user_id;
    if back <= 0 then return; end if;
    insert into public.xp_ledger (user_id, event, rule_id, source_uid, points, details)
    values (s.user_id, 'reversal', last.rule_id, last.source_uid, -back, last.details);
    update public.user_xp set total_xp = total_xp - back, updated_at = now() where user_id = s.user_id;
  end if;
end $$;
revoke all on function private.task_coins(public.sync_items, boolean) from public, anon, authenticated;

create or replace function private.xp_evaluate(s public.sync_items, p_capped boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare d jsonb := s.data;
begin
  if s.deleted then return; end if;
  if s.kind = 'tasks' then
    perform private.task_coins(s, p_capped);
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
