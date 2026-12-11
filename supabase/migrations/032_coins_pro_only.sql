-- 032: only Pro earns Coins (owner decision 2026-12-12).
-- Every earning path checks Pro: xp_award (every activity rule), rp_credit
-- (challenge bonuses) and rp_on_sync (streak milestones); rp_mirror_xp copies
-- the last two into Coins. Free and Basic
-- keep what they have: balance and level freeze, nothing is taken away.
-- Admin corrections (xp_adjust) and spending (redeem_offer, Pro-only) are untouched.
-- ponytail: a lapsed-then-renewed Pro can be paid for old items that sync again
-- after renewal; the daily caps bound it. Add a first_seen_at >= pro_since test if abused.
--
-- Rollback: re-create the three functions without the has_pro line (011, 017, 012).

create or replace function private.xp_award(p_user uuid, p_event text, p_rule text, p_uid text,
                                            p_units integer, p_capped boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  r   public.xp_rules;
  pts int;
  used int;
begin
  if not private.has_pro(p_user) then return; end if;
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

create or replace function private.rp_credit(p_user uuid, p_challenge text, p_start date, p_rule text,
                                             p_points integer, p_units integer)
returns void language plpgsql security definer set search_path = '' as $$
declare paid int; owed int;
begin
  if not private.has_pro(p_user) then return; end if;
  select coalesce(sum(l.delta), 0) into paid from public.rp_ledger l
   where l.user_id = p_user and l.reason = 'challenge'
     and l.details->>'challenge' = p_challenge and l.details->>'period_start' = p_start::text;
  owed := p_points - paid;
  if owed <= 0 then return; end if;
  insert into public.rp_ledger (user_id, delta, reason, rule_id, idempotency_key, details)
  values (p_user, owed, 'challenge', p_rule, 'ch:' || p_challenge || ':' || p_start || ':' || p_rule,
          jsonb_build_object('challenge', p_challenge, 'period_start', p_start::text, 'units', p_units, 'tier', p_points))
  on conflict (user_id, idempotency_key) do nothing;
  if found then
    insert into public.user_rp (user_id, balance) values (p_user, owed)
    on conflict (user_id) do update set balance = public.user_rp.balance + excluded.balance, updated_at = now();
  end if;
end $$;

create or replace function private.rp_on_sync() returns trigger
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
  if not private.has_pro(new.user_id) then return null; end if;
  day := (new.data->>'log_date')::bigint;
  back := private.rp_walk(new.user_id, new.data->>'habit_id', day, -86400);
  if back.n < 1 then return null; end if;
  fwd  := private.rp_walk(new.user_id, new.data->>'habit_id', day + 86400, 86400);
  streak    := back.n + fwd.n;
  start_day := back.last_day;
  for r in select * from public.rp_rules where active and kind = 'streak' and days <= streak loop
    hit_day := start_day + (r.days - 1) * 86400;
    k := r.rule_id || ':' || floor(hit_day / (r.days * 86400.0))::bigint;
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
  raise warning 'rp_on_sync skipped %: %', new.uid, sqlerrm;
  return null;
end $$;
