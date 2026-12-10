-- 016_habit_categories.sql — Revision B1: configurable habit categories.
-- Design: docs/taskera/architecture/rewards-system-design.md §B2 (approved 2026-12-10, B0).
--
-- * habits.category (client column, synced in sync_items.data) → one row here.
-- * XP per category is a normal xp_rules row (event habit_checkin), so the
--   existing 150/day habit cap still applies across all categories.
-- * Uncategorised habits ('other' / null) keep the original 10 XP rule (E1).
-- * rp_challenge marks which categories count toward an RP challenge (017);
--   min_minutes is the PLANNED duration a habit needs to qualify. Doing more
--   never earns more.
-- * XP values are product assumptions [A] from the brief, editable here.
--
-- Rollback:
--   (restore private.xp_evaluate from 011_xp_engine.sql)
--   drop table public.habit_categories;
--   delete from public.xp_rules where rule_id like 'habit\_%' and rule_id <> 'habit_checkin';

insert into public.xp_rules (rule_id, event, points, daily_cap) values
  ('habit_walk',     'habit_checkin',  8, 150),
  ('habit_run',      'habit_checkin', 10, 150),
  ('habit_cycle',    'habit_checkin',  8, 150),
  ('habit_yoga',     'habit_checkin',  6, 150),
  ('habit_stretch',  'habit_checkin',  4, 150),
  ('habit_strength', 'habit_checkin', 10, 150),
  ('habit_read',     'habit_checkin',  5, 150),
  ('habit_study',    'habit_checkin',  8, 150),
  ('habit_mind',     'habit_checkin',  4, 150),
  ('habit_plan',     'habit_checkin',  5, 150);

create table public.habit_categories (
  id           text primary key,
  grp          text not null check (grp in ('fitness', 'learning', 'wellbeing', 'productivity', 'other')),
  xp_rule_id   text not null references public.xp_rules (rule_id),
  rp_challenge text check (rp_challenge in ('fitness')),
  min_minutes  int  check (min_minutes > 0),
  sort         int  not null default 0,
  active       boolean not null default true
);

insert into public.habit_categories (id, grp, xp_rule_id, rp_challenge, min_minutes, sort) values
  ('walk',         'fitness',      'habit_walk',     'fitness', 30,  1),
  ('run',          'fitness',      'habit_run',      'fitness', 20,  2),
  ('jog',          'fitness',      'habit_run',      'fitness', 20,  3),
  ('cycle',        'fitness',      'habit_cycle',    'fitness', 20,  4),
  ('yoga',         'fitness',      'habit_yoga',     'fitness', 20,  5),
  ('stretch',      'fitness',      'habit_stretch',  null,      null, 6),
  ('strength',     'fitness',      'habit_strength', 'fitness', null, 7),
  ('gym',          'fitness',      'habit_strength', 'fitness', null, 8),
  ('read',         'learning',     'habit_read',     null,      20,  10),
  ('study',        'learning',     'habit_study',    null,      30,  11),
  ('skill',        'learning',     'habit_study',    null,      30,  12),
  ('language',     'learning',     'habit_study',    null,      30,  13),
  ('prof_dev',     'learning',     'habit_study',    null,      30,  14),
  ('meditate',     'wellbeing',    'habit_mind',     null,      10,  20),
  ('journal',      'wellbeing',    'habit_mind',     null,      null, 21),
  ('sleep',        'wellbeing',    'habit_mind',     null,      null, 22),
  ('routine',      'wellbeing',    'habit_mind',     null,      null, 23),
  ('morning_plan', 'productivity', 'habit_plan',     null,      null, 30),
  ('deep_work',    'productivity', 'habit_plan',     null,      null, 31),
  ('weekly_plan',  'productivity', 'habit_plan',     null,      null, 32),
  ('other',        'other',        'habit_checkin',  null,      null, 99);

alter table public.habit_categories enable row level security;
create policy "read habit categories" on public.habit_categories for select to authenticated using (true);
revoke all on public.habit_categories from anon, authenticated;
grant select on public.habit_categories to authenticated;

-- Category of a habit as synced now. Read at check-in time; the chosen
-- rule_id is stored in xp_ledger, so later category edits never rewrite history.
create function private.habit_category(p_user uuid, p_habit text)
returns public.habit_categories language sql stable security definer set search_path = '' as $$
  select c.* from public.habit_categories c
   where c.active and c.id = coalesce(
     (select s.data->>'category' from public.sync_items s
       where s.user_id = p_user and s.kind = 'habits' and s.uid = p_habit and not s.deleted),
     'other')
$$;

create or replace function private.xp_evaluate(s public.sync_items, p_capped boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare d jsonb := s.data;
begin
  if s.deleted then return; end if;
  if s.kind = 'tasks' and (d->>'is_done') in ('1', 'true') then
    perform private.xp_award(s.user_id, 'task_done',
      'task_done_q' || coalesce(d->>'quadrant', '0'), s.uid, 1, p_capped);
  elsif s.kind = 'habit_logs' and coalesce(d->>'is_skipped', '0') not in ('1', 'true') then
    perform private.xp_award(s.user_id, 'habit_checkin',
      coalesce((private.habit_category(s.user_id, d->>'habit_id')).xp_rule_id, 'habit_checkin'),
      s.uid, 1, p_capped);
  elsif s.kind = 'focus_sessions' and (d->>'completed') in ('1', 'true') then
    perform private.xp_award(s.user_id, 'focus', 'focus_minute', s.uid,
      least(coalesce((d->>'duration_seconds')::numeric, 0)::int / 60, 60), p_capped);
  elsif s.kind = 'goals' and coalesce((d->>'progress_pct')::numeric, 0) >= 1 then
    perform private.xp_award(s.user_id, 'goal_complete', 'goal_complete', s.uid, 1, p_capped);
  end if;
exception when others then
  raise warning 'xp_evaluate skipped % %: %', s.kind, s.uid, sqlerrm;  -- never block sync
end $$;

revoke all on all functions in schema private from public, anon, authenticated;
