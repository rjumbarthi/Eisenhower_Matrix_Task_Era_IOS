-- 011_xp_engine.sql — Phase 2: server-authoritative XP.
-- Design: docs/progression_rewards_data_model.md §2.
--
-- Every completion already arrives through sync_push → public.sync_items. An
-- AFTER trigger evaluates each row against xp_rules and appends to xp_ledger.
-- * Idempotent: unique (user_id, event, source_uid) — toggling a task done /
--   undone / done, or the same check-in from two devices, awards once.
-- * Append-only: clients can only SELECT their own rows; no write grants.
-- * Never breaks sync: evaluation errors are swallowed (an award may be
--   missed; user data is never rejected).
-- * sync_push holds a per-user advisory lock, so daily caps can't race.
-- * XP is NOT Reward Points. Nothing here converts to RP.
--
-- Data formats (verified on prod): booleans are 0/1 numbers, dates are epoch
-- seconds, goals.progress_pct is a 0..1 fraction.
--
-- Rollback:
--   drop trigger xp_award on public.sync_items;
--   drop table public.user_xp, public.xp_ledger, public.xp_rules;
--   drop schema private cascade;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

-- ── Rules (config, editable without a release) ───────────────────────────────
create table public.xp_rules (
  rule_id    text primary key,
  event      text not null,
  points     int  not null check (points >= 0),     -- per unit
  daily_cap  int  check (daily_cap > 0),            -- per user per event per UTC day; null = none
  active     boolean not null default true,
  updated_at timestamptz not null default now()
);
-- Experimental starting values. Q2 (important, not urgent) pays most — the
-- Covey habit TaskEra exists to build.
insert into public.xp_rules (rule_id, event, points, daily_cap) values
  ('task_done_q0', 'task_done',     5, 200),   -- inbox / unsorted
  ('task_done_q1', 'task_done',    10, 200),   -- urgent + important
  ('task_done_q2', 'task_done',    15, 200),   -- important, not urgent
  ('task_done_q3', 'task_done',     5, 200),   -- urgent, not important
  ('task_done_q4', 'task_done',     2, 200),   -- neither
  ('habit_checkin','habit_checkin',10, 150),   -- one per habit per day; cap stops back-dated farming
  ('focus_minute', 'focus',         1, 240),   -- per completed minute, ≤ 60 per session
  ('goal_complete','goal_complete',100, null);

-- ── Ledger + running total ───────────────────────────────────────────────────
create table public.xp_ledger (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users (id) on delete cascade,
  event      text not null,
  rule_id    text not null references public.xp_rules (rule_id),
  source_uid text not null,                       -- sync_items.uid
  points     int  not null check (points > 0),
  awarded_at timestamptz not null default now(),
  unique (user_id, event, source_uid)
);
create index xp_ledger_user_event_day on public.xp_ledger (user_id, event, awarded_at);

create table public.user_xp (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  total_xp   bigint not null default 0,
  updated_at timestamptz not null default now()
);

alter table public.xp_rules  enable row level security;
alter table public.xp_ledger enable row level security;
alter table public.user_xp   enable row level security;
create policy "read xp rules"  on public.xp_rules  for select to authenticated using (true);
create policy "read own xp"    on public.xp_ledger for select to authenticated using ((select auth.uid()) = user_id);
create policy "read own total" on public.user_xp   for select to authenticated using ((select auth.uid()) = user_id);
revoke all on public.xp_rules, public.xp_ledger, public.user_xp from anon, authenticated;
grant select on public.xp_rules, public.xp_ledger, public.user_xp to authenticated;

-- ── Award ────────────────────────────────────────────────────────────────────
create function private.xp_award(
  p_user uuid, p_event text, p_rule text, p_uid text, p_units int, p_capped boolean
) returns void language plpgsql security definer set search_path = '' as $$
declare
  r   public.xp_rules;
  pts int;
  used int;
begin
  select * into r from public.xp_rules where rule_id = p_rule and active and event = p_event;
  if not found then return; end if;
  pts := r.points * greatest(p_units, 0);
  if pts <= 0 then return; end if;
  if p_capped and r.daily_cap is not null then
    select coalesce(sum(points), 0) into used from public.xp_ledger
     where user_id = p_user and event = p_event and awarded_at >= date_trunc('day', now());
    pts := least(pts, r.daily_cap - used);
    if pts <= 0 then return; end if;
  end if;
  insert into public.xp_ledger (user_id, event, rule_id, source_uid, points)
  values (p_user, p_event, p_rule, p_uid, pts)
  on conflict (user_id, event, source_uid) do nothing;
  if found then
    insert into public.user_xp (user_id, total_xp) values (p_user, pts)
    on conflict (user_id) do update
      set total_xp = public.user_xp.total_xp + excluded.total_xp, updated_at = now();
  end if;
end $$;

create function private.xp_evaluate(s public.sync_items, p_capped boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare d jsonb := s.data;
begin
  if s.deleted then return; end if;
  if s.kind = 'tasks' and (d->>'is_done') in ('1', 'true') then
    perform private.xp_award(s.user_id, 'task_done',
      'task_done_q' || coalesce(d->>'quadrant', '0'), s.uid, 1, p_capped);
  elsif s.kind = 'habit_logs' and coalesce(d->>'is_skipped', '0') not in ('1', 'true') then
    perform private.xp_award(s.user_id, 'habit_checkin', 'habit_checkin', s.uid, 1, p_capped);
  elsif s.kind = 'focus_sessions' and (d->>'completed') in ('1', 'true') then
    perform private.xp_award(s.user_id, 'focus', 'focus_minute', s.uid,
      least(coalesce((d->>'duration_seconds')::numeric, 0)::int / 60, 60), p_capped);
  elsif s.kind = 'goals' and coalesce((d->>'progress_pct')::numeric, 0) >= 1 then
    perform private.xp_award(s.user_id, 'goal_complete', 'goal_complete', s.uid, 1, p_capped);
  end if;
exception when others then
  raise warning 'xp_evaluate skipped % %: %', s.kind, s.uid, sqlerrm;  -- never block sync
end $$;

create function private.xp_on_sync() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.xp_evaluate(new, true);
  return null;
end $$;

revoke all on all functions in schema private from public, anon, authenticated;

create trigger xp_award after insert or update on public.sync_items
  for each row execute function private.xp_on_sync();

-- Live level updates in the app (RLS still limits each client to its own row).
alter publication supabase_realtime add table public.user_xp;

-- ── One-time backfill: existing completions count (uncapped, in sync order) ──
select private.xp_evaluate(s, false) from public.sync_items s order by s.seq;
