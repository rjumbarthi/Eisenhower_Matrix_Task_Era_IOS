-- 017_rp_challenges.sql — Revision B2: weekly / 30-day RP challenges.
-- Design: docs/taskera/architecture/rewards-system-design.md §B3 (approved 2026-12-10).
--
-- * Streak milestones (012) are retired (E2): rules set inactive, awarded RP stays.
-- * A qualifying action becomes one row in rp_units (server-only writes):
--     fitness: check-in on a habit whose category has rp_challenge='fitness'
--              and planned duration ≥ min_minutes; 1 per local day.
--     tasks:   "meaningful" task done — Q2 or P1/P2, done ≥ 1 h after it was
--              created; ≤ 2 per day. Creating/deleting tasks earns nothing.
--   Same anti-backfill rule as 012: it must reach the server within 2 days
--   (habit: of its log day; task: of done_at). Late or back-dated = no unit.
-- * Weekly rules pay the HIGHEST tier reached, as deltas: reaching 3 → +10,
--   then 4 → +5, then 5 → +5 (total 20). Never stacked.
-- * 30-day rule: 12 distinct active days (any unit) in consecutive 30-day
--   windows anchored on the user's first unit → +40 once per window.
-- * Day buckets: habit log_date is local midnight (epoch s); +12 h before
--   the UTC date cast gives the local calendar date for offsets within ±12 h.
--   ponytail: task days use the UTC date of done_at (no user timezone on the
--   server); store a tz offset in profile if users notice the edge.
-- * Every award carries details {challenge, period_start, units, tier} so the
--   ledger can explain itself.
--
-- Rollback:
--   drop trigger rp_challenge on public.sync_items;
--   drop function private.rp_challenge_on_sync(); drop function private.rp_unit_add(uuid,text,date,text);
--   drop table public.rp_units;
--   delete from public.rp_rules where kind <> 'streak'; update public.rp_rules set active = true;
--   alter table public.rp_rules drop column challenge, drop column threshold;

-- ── Rules ────────────────────────────────────────────────────────────────────
alter table public.rp_rules drop constraint rp_rules_kind_check;
alter table public.rp_rules
  add constraint rp_rules_kind_check check (kind in ('streak', 'weekly_count', 'window_active_days')),
  add column challenge text check (challenge in ('fitness', 'tasks', 'any')),
  add column threshold int  check (threshold > 0);

update public.rp_rules set active = false, updated_at = now() where kind = 'streak';

-- Pilot values [A] from the brief; `days` = period length.
insert into public.rp_rules (rule_id, kind, challenge, days, threshold, points) values
  ('fitness_w3', 'weekly_count',       'fitness',  7,  3, 10),
  ('fitness_w4', 'weekly_count',       'fitness',  7,  4, 15),
  ('fitness_w5', 'weekly_count',       'fitness',  7,  5, 20),
  ('tasks_w3',   'weekly_count',       'tasks',    7,  3,  5),
  ('tasks_w5',   'weekly_count',       'tasks',    7,  5, 10),
  ('active_30',  'window_active_days', 'any',     30, 12, 40);

-- ── Qualifying units ─────────────────────────────────────────────────────────
create table public.rp_units (
  user_id    uuid not null references auth.users (id) on delete cascade,
  challenge  text not null check (challenge in ('fitness', 'tasks')),
  day        date not null,
  source_uid text not null,                       -- sync_items.uid
  created_at timestamptz not null default now(),
  primary key (user_id, challenge, source_uid)
);
create index rp_units_user_day on public.rp_units (user_id, day);

alter table public.rp_units enable row level security;
create policy "read own rp units" on public.rp_units for select to authenticated
  using ((select auth.uid()) = user_id);
revoke all on public.rp_units from anon, authenticated;
grant select on public.rp_units to authenticated;

-- Credits RP up to p_points, minus what this period already paid.
create function private.rp_credit(p_user uuid, p_challenge text, p_start date, p_rule text,
                                  p_points int, p_units int)
returns void language plpgsql security definer set search_path = '' as $$
declare
  paid  int;
  owed  int;
begin
  select coalesce(sum(l.delta), 0) into paid from public.rp_ledger l
   where l.user_id = p_user and l.reason = 'challenge'
     and l.details->>'challenge' = p_challenge and l.details->>'period_start' = p_start::text;
  owed := p_points - paid;
  if owed <= 0 then return; end if;
  insert into public.rp_ledger (user_id, delta, reason, rule_id, idempotency_key, details)
  values (p_user, owed, 'challenge', p_rule, 'ch:' || p_challenge || ':' || p_start || ':' || p_rule,
          jsonb_build_object('challenge', p_challenge, 'period_start', p_start::text,
                             'units', p_units, 'tier', p_points))
  on conflict (user_id, idempotency_key) do nothing;
  if found then
    insert into public.user_rp (user_id, balance) values (p_user, owed)
    on conflict (user_id) do update
      set balance = public.user_rp.balance + excluded.balance, updated_at = now();
  end if;
end $$;

-- Adds one unit (respecting the per-day cap) and pays any tier now reached.
create function private.rp_unit_add(p_user uuid, p_challenge text, p_day date, p_uid text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  per_day int := case p_challenge when 'fitness' then 1 else 2 end;
  wk      date := p_day - (extract(isodow from p_day)::int - 1);   -- Monday
  n       int;
  r       public.rp_rules;
  first_d date;
  win     date;
begin
  if (select count(*) from public.rp_units
       where user_id = p_user and challenge = p_challenge and day = p_day) >= per_day then
    return;
  end if;
  insert into public.rp_units (user_id, challenge, day, source_uid)
  values (p_user, p_challenge, p_day, p_uid)
  on conflict do nothing;
  if not found then return; end if;

  -- Weekly: highest tier reached this week.
  select count(*) into n from public.rp_units
   where user_id = p_user and challenge = p_challenge and day between wk and wk + 6;
  select * into r from public.rp_rules
   where active and kind = 'weekly_count' and challenge = p_challenge and threshold <= n
   order by points desc limit 1;
  if found then
    perform private.rp_credit(p_user, p_challenge, wk, r.rule_id, r.points, n);
  end if;

  -- 30-day active days.
  for r in select * from public.rp_rules where active and kind = 'window_active_days' loop
    select min(day) into first_d from public.rp_units where user_id = p_user;
    win := first_d + ((p_day - first_d) / r.days) * r.days;
    select count(distinct day) into n from public.rp_units
     where user_id = p_user and day between win and win + r.days - 1;
    if n >= r.threshold then
      perform private.rp_credit(p_user, r.challenge, win, r.rule_id, r.points, n);
    end if;
  end loop;
end $$;

create function private.rp_challenge_on_sync() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  d   jsonb := new.data;
  cat public.habit_categories;
  ts  bigint;
begin
  if new.deleted then return null; end if;

  if new.kind = 'habit_logs' and coalesce(d->>'is_skipped', '0') not in ('1', 'true') then
    ts := (d->>'log_date')::bigint;
    if new.first_seen_at not between to_timestamp(ts) - interval '1 hour'
                                 and to_timestamp(ts) + interval '2 days' then
      return null;
    end if;
    cat := private.habit_category(new.user_id, d->>'habit_id');
    if cat.rp_challenge is null then return null; end if;
    if cat.min_minutes is not null and coalesce((
         select (s.data->>'duration_minutes')::int from public.sync_items s
          where s.user_id = new.user_id and s.kind = 'habits' and s.uid = d->>'habit_id'), 0)
       < cat.min_minutes then
      return null;
    end if;
    perform private.rp_unit_add(new.user_id, cat.rp_challenge,
      (to_timestamp(ts + 43200) at time zone 'UTC')::date, new.uid);

  elsif new.kind = 'tasks' and (d->>'is_done') in ('1', 'true') then
    ts := (d->>'done_at')::bigint;
    if ts is null or to_timestamp(ts) not between now() - interval '2 days' and now() + interval '1 hour' then
      return null;
    end if;
    if not (d->>'quadrant' = '2' or d->>'priority' in ('P1', 'P2')) then return null; end if;
    if ts - coalesce((d->>'created_at')::bigint, ts) < 3600 then return null; end if;
    perform private.rp_unit_add(new.user_id, 'tasks',
      (to_timestamp(ts) at time zone 'UTC')::date, new.uid);
  end if;
  return null;
exception when others then
  raise warning 'rp_challenge_on_sync skipped %: %', new.uid, sqlerrm;  -- never block sync
  return null;
end $$;

revoke all on all functions in schema private from public, anon, authenticated;

create trigger rp_challenge after insert or update on public.sync_items
  for each row execute function private.rp_challenge_on_sync();
