-- 012_rp_streak_milestones.sql — Phase 4: Reward Points for habit streaks.
-- Design: docs/progression_rewards_data_model.md §3–4.
--
-- * RP is a separate currency: own rules, own ledger, no reference to XP.
--   Not cash; no withdraw/transfer path exists. Redemption is Phase 8.
-- * Awarded automatically by a trigger on synced habit check-ins (no client
--   call to forge). Every day of a streak must be server-verified:
--     reached the server between 1 h before that local day began and 2 days
--     after (sync_items.first_seen_at, server clock). Back-filled history
--     and pre-logged future days never count.
--   Consequence: logs synced >2 days late (long offline) don't count.
-- * Anti-farming cap: one award per rule per N-day window across ALL habits
--   (key = rule:window), so 20 trivial habits earn the same as one.
--   Max ≈ 100/7d + 300/30d + 750/90d.
-- * Append-only ledger; balance kept in user_rp (never negative).
-- * Existing logs predate first_seen_at (all stamped when 010 ran), so no
--   historical RP is granted — history can't be verified.
--
-- Rollback:
--   drop trigger rp_award on public.sync_items;
--   drop function private.rp_on_sync(), private.rp_walk(uuid, text, bigint, bigint);
--   drop table public.user_rp, public.rp_ledger, public.rp_rules;

create table public.rp_rules (
  rule_id    text primary key,
  kind       text not null check (kind = 'streak'),
  days       int  not null check (days > 0),
  points     int  not null check (points > 0),
  active     boolean not null default true,
  updated_at timestamptz not null default now()
);
insert into public.rp_rules (rule_id, kind, days, points) values
  ('streak_7',  'streak',  7, 100),
  ('streak_30', 'streak', 30, 300),
  ('streak_90', 'streak', 90, 750);

create table public.rp_ledger (
  id              bigint generated always as identity primary key,
  user_id         uuid not null references auth.users (id) on delete cascade,
  delta           int  not null check (delta <> 0),
  reason          text not null,
  rule_id         text references public.rp_rules (rule_id),
  idempotency_key text not null,
  details         jsonb,
  created_at      timestamptz not null default now(),
  unique (user_id, idempotency_key)
);

create table public.user_rp (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  balance    bigint not null default 0 check (balance >= 0),
  updated_at timestamptz not null default now()
);

alter table public.rp_rules  enable row level security;
alter table public.rp_ledger enable row level security;
alter table public.user_rp   enable row level security;
create policy "read rp rules"     on public.rp_rules  for select to authenticated using (true);
create policy "read own rp"       on public.rp_ledger for select to authenticated using ((select auth.uid()) = user_id);
create policy "read own rp total" on public.user_rp   for select to authenticated using ((select auth.uid()) = user_id);
revoke all on public.rp_rules, public.rp_ledger, public.user_rp from anon, authenticated;
grant select on public.rp_rules, public.rp_ledger, public.user_rp to authenticated;

-- Walk consecutive verified check-in days for one habit from p_day (local
-- midnight, epoch s) in direction p_step (-86400 back, +86400 forward),
-- inclusive. Returns the count and the last day found. Looks days up by
-- primary key and re-anchors on each found log_date, so DST's 23/25-hour
-- days don't drift.
create function private.rp_walk(p_user uuid, p_habit text, p_day bigint, p_step bigint,
                                out n int, out last_day bigint)
language plpgsql stable security definer set search_path = '' as $$
declare
  d bigint := p_day;
  found_day bigint;
begin
  n := 0;
  loop
    found_day := null;
    select (s.data->>'log_date')::bigint into found_day
      from public.sync_items s
     where s.user_id = p_user
       and s.uid in ('habit_logs:' || p_habit || '|' || d,
                     'habit_logs:' || p_habit || '|' || (d - 3600),
                     'habit_logs:' || p_habit || '|' || (d + 3600))
       and not s.deleted
       and coalesce(s.data->>'is_skipped', '0') not in ('1', 'true')
       and s.first_seen_at between to_timestamp((s.data->>'log_date')::bigint) - interval '1 hour'
                               and to_timestamp((s.data->>'log_date')::bigint) + interval '2 days'
     limit 1;
    exit when found_day is null;
    n := n + 1;
    last_day := found_day;
    exit when n >= 366;
    d := found_day + p_step;
  end loop;
end $$;

create function private.rp_on_sync() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  r         public.rp_rules;
  day       bigint;
  back      record;
  fwd       record;
  streak    int;
  start_day bigint;
  hit_day   bigint;
  k         text;
begin
  if new.kind <> 'habit_logs' or new.deleted then return null; end if;
  day := (new.data->>'log_date')::bigint;
  -- Whole streak containing this day: syncs can arrive in any order.
  back := private.rp_walk(new.user_id, new.data->>'habit_id', day, -86400);
  if back.n < 1 then return null; end if;              -- this day itself unverified
  fwd  := private.rp_walk(new.user_id, new.data->>'habit_id', day + 86400, 86400);
  streak    := back.n + fwd.n;
  start_day := back.last_day;                          -- exact first day: stable key
  for r in select * from public.rp_rules where active and kind = 'streak' and days <= streak loop
    hit_day := start_day + (r.days - 1) * 86400;              -- day the milestone was reached
    k := r.rule_id || ':' || floor(hit_day / (r.days * 86400.0))::bigint;
    -- Rolling cap: a late-synced early day shifts hit_day by a day and could
    -- land in the next window; one award per rule per N days stops that.
    continue when exists (
      select 1 from public.rp_ledger l
       where l.user_id = new.user_id and l.rule_id = r.rule_id
         and abs((l.details->>'reached')::bigint - hit_day) < r.days * 86400);
    insert into public.rp_ledger (user_id, delta, reason, rule_id, idempotency_key, details)
    values (new.user_id, r.points, 'streak milestone', r.rule_id, k,
            jsonb_build_object('habit', new.data->>'habit_id', 'streak_start', start_day, 'reached', hit_day))
    on conflict (user_id, idempotency_key) do nothing;
    if found then
      insert into public.user_rp (user_id, balance) values (new.user_id, r.points)
      on conflict (user_id) do update
        set balance = public.user_rp.balance + excluded.balance, updated_at = now();
    end if;
  end loop;
  return null;
exception when others then
  raise warning 'rp_on_sync skipped %: %', new.uid, sqlerrm;  -- never block sync
  return null;
end $$;

revoke all on all functions in schema private from public, anon, authenticated;

create trigger rp_award after insert or update on public.sync_items
  for each row execute function private.rp_on_sync();

alter publication supabase_realtime add table public.user_rp;
