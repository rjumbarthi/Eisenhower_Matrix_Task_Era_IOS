-- 033: community Coin bank + weekly leaderboard (owner-approved 2026-12-12).
--
-- Overall daily cap: 300 Coins from ACTIVITY (tasks, habits, focus, goals) per user per UTC day,
-- on top of the existing per-rule caps. Challenge bonuses and bank claims sit outside it.
-- Bank: when a day ends, each Pro user who earned that day contributes (300 - earned) to the bank.
--   * Only users who earned something contribute, so inactive accounts do not mint Coins.
--   * The bank has no size limit and starts from today (no history is back-filled).
-- Claim: a Pro user who reached the cap TODAY may tap to claim, first come, up to 50 a day.
--   Claimed Coins count as earned (balance, lifetime, leaderboard).
-- Leaderboard: Coins earned this week (resets Monday UTC). Opt-in, pseudonyms only. Everyone
--   signed in can view it; only users who are Pro now appear.
--
-- Rollback: drop the three public functions, private.bank_roll, private.coin_daily_cap,
--   public.coin_bank_days, column community_profiles.leaderboard; delete xp_rules 'bank_claim';
--   re-create private.xp_award from 032 and the user_skill_xp view from 011.

create or replace function private.coin_daily_cap() returns int
language sql immutable as $$ select 300 $$;

alter table public.community_profiles add column leaderboard boolean not null default false;

insert into public.xp_rules (rule_id, event, points, daily_cap, active)
values ('bank_claim', 'bank_claim', 0, null, false)   -- ledger-only, like 'bonus'
on conflict (rule_id) do nothing;

-- Claims are earned Coins, not an activity skill.
create or replace view public.user_skill_xp as
 select user_id,
        case rule_id
          when 'task_done_q2' then 'planning'
          when 'habit_checkin' then 'consistency'
          when 'focus_minute' then 'focus'
          when 'goal_complete' then 'achievement'
          else 'execution'
        end as skill,
        sum(points) as xp
   from public.xp_ledger
  where event <> all (array['redeem', 'adjust', 'bonus', 'bank_claim'])
  group by user_id, 2;

create table public.coin_bank_days (
  day          date primary key,
  unused       int  not null check (unused >= 0),
  contributors int  not null check (contributors >= 0)
);
alter table public.coin_bank_days enable row level security;
revoke all on public.coin_bank_days from anon, authenticated;
-- The bank starts empty from today.
insert into public.coin_bank_days values (((now() at time zone 'utc')::date) - 1, 0, 0);

-- xp_award = 032's version + the overall daily cap.
create or replace function private.xp_award(p_user uuid, p_event text, p_rule text, p_uid text,
                                            p_units integer, p_capped boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  r        public.xp_rules;
  pts      int;
  used     int;
  used_all int;
begin
  if not private.has_pro(p_user) then return; end if;
  select * into r from public.xp_rules where rule_id = p_rule and active and event = p_event;
  if not found then return; end if;
  pts := r.points * greatest(p_units, 0);
  if pts <= 0 then return; end if;
  if p_capped then
    if r.daily_cap is not null then
      select coalesce(sum(points), 0) into used from public.xp_ledger
       where user_id = p_user and event = p_event and awarded_at >= date_trunc('day', now());
      pts := least(pts, r.daily_cap - used);
    end if;
    select coalesce(sum(points), 0) into used_all from public.xp_ledger
     where user_id = p_user and awarded_at >= date_trunc('day', now())
       and event in ('task_done', 'habit_checkin', 'focus', 'goal_complete');
    pts := least(pts, private.coin_daily_cap() - used_all);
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

-- Finalise every finished day that is not yet in coin_bank_days.
create or replace function private.bank_roll() returns void
language plpgsql security definer set search_path = '' as $$
declare d date; today date := (now() at time zone 'utc')::date;
begin
  perform pg_advisory_xact_lock(hashtext('coin_bank'));
  select max(day) + 1 into d from public.coin_bank_days;
  while d < today loop
    insert into public.coin_bank_days (day, unused, contributors)
    select d, coalesce(sum(greatest(private.coin_daily_cap() - e, 0)), 0)::int, count(*)::int
      from (select user_id, sum(points)::int e from public.xp_ledger
             where event in ('task_done', 'habit_checkin', 'focus', 'goal_complete')
               and (awarded_at at time zone 'utc')::date = d
             group by user_id having sum(points) > 0) x;
    d := d + 1;
  end loop;
end $$;

create or replace function private.bank_balance() returns int
language sql stable security definer set search_path = '' as $$
  select greatest(coalesce((select sum(unused) from public.coin_bank_days), 0)
                - coalesce((select sum(points) from public.xp_ledger where event = 'bank_claim'), 0), 0)::int
$$;

create or replace function public.coin_bank_status() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid     uuid := auth.uid();
  start   timestamptz := date_trunc('day', now());
  earned  int; claimed int; bal int; pro boolean; why text;
begin
  if uid is null then raise exception 'not_signed_in'; end if;
  perform private.bank_roll();
  select coalesce(sum(points), 0) into earned from public.xp_ledger
   where user_id = uid and awarded_at >= start
     and event in ('task_done', 'habit_checkin', 'focus', 'goal_complete');
  select coalesce(sum(points), 0) into claimed from public.xp_ledger
   where user_id = uid and awarded_at >= start and event = 'bank_claim';
  bal := private.bank_balance();
  pro := private.has_pro(uid);
  why := case when not pro then 'pro_required'
              when earned < private.coin_daily_cap() then 'cap_not_reached'
              when claimed >= 50 then 'daily_claim_limit'
              when bal <= 0 then 'bank_empty' end;
  return jsonb_build_object('balance', bal, 'earned_today', earned, 'cap', private.coin_daily_cap(),
                            'claimed_today', claimed, 'claim_limit', 50,
                            'can_claim', why is null, 'reason', why);
end $$;

create or replace function public.claim_coin_bank() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  s   jsonb; amt int; n int;
begin
  if uid is null then raise exception 'not_signed_in'; end if;
  if not coalesce((select enabled from public.app_flags where key = 'community'), false) then
    raise exception 'community_disabled';
  end if;
  perform pg_advisory_xact_lock(hashtext('coin_bank_claim'));   -- first come, one at a time
  s := public.coin_bank_status();
  if s->>'reason' is not null then raise exception '%', s->>'reason'; end if;
  amt := least((s->>'claim_limit')::int - (s->>'claimed_today')::int, (s->>'balance')::int);
  select count(*) + 1 into n from public.xp_ledger
   where user_id = uid and event = 'bank_claim' and awarded_at >= date_trunc('day', now());
  insert into public.xp_ledger (user_id, event, rule_id, source_uid, points)
  values (uid, 'bank_claim', 'bank_claim', 'bank:' || (now() at time zone 'utc')::date || ':' || n, amt);
  insert into public.user_xp (user_id, total_xp) values (uid, amt)
  on conflict (user_id) do update
    set total_xp = public.user_xp.total_xp + excluded.total_xp, updated_at = now();
  return jsonb_build_object('claimed', amt, 'balance', (s->>'balance')::int - amt);
end $$;

create or replace function public.set_leaderboard(p_on boolean) returns boolean
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'not_signed_in'; end if;
  perform private.community_ensure_profile(uid);
  update public.community_profiles set leaderboard = coalesce(p_on, false), updated_at = now()
   where user_id = uid;
  return coalesce(p_on, false);
end $$;

create or replace function public.leaderboard_opted_in() returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select leaderboard from public.community_profiles where user_id = auth.uid()), false)
$$;

-- Top 50 this week, plus the caller's own row if they are outside it.
create or replace function public.leaderboard_week()
returns table (rank int, pseudonym text, coins int, is_me boolean)
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  if not coalesce((select enabled from public.app_flags where key = 'community'), false) then return; end if;
  return query
    with w as (select l.user_id, sum(l.points)::int c from public.xp_ledger l
                where l.awarded_at >= date_trunc('week', now()) and l.event not in ('redeem', 'adjust')
                group by l.user_id),
         r as (select w.user_id, cp.pseudonym, w.c, rank() over (order by w.c desc)::int rk
                 from w join public.community_profiles cp on cp.user_id = w.user_id
                where cp.leaderboard and w.c > 0 and private.has_pro(w.user_id))
    select r.rk, r.pseudonym, r.c, r.user_id = auth.uid()
      from r where r.rk <= 50 or r.user_id = auth.uid()
     order by r.rk, r.pseudonym;
end $$;

revoke all on function private.bank_roll(), private.bank_balance(), private.coin_daily_cap() from public, anon, authenticated;
revoke all on function public.coin_bank_status(), public.claim_coin_bank(), public.set_leaderboard(boolean),
                       public.leaderboard_opted_in(), public.leaderboard_week() from public, anon;
grant execute on function public.coin_bank_status(), public.claim_coin_bank(), public.set_leaderboard(boolean),
                          public.leaderboard_opted_in(), public.leaderboard_week() to authenticated;
