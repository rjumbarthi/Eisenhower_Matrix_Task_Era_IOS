-- 035: the overall cap is 350 Coins a MONTH (owner, 2026-12-12), replacing 033's 300 a day.
--   * Activity earnings (tasks, habits, focus, goals) stop at 350 per UTC calendar month.
--     Per-rule daily caps stay. Challenge bonuses and bank claims sit outside the cap.
--   * Bank: when a month ends, each Pro user who earned that month adds (350 - earned).
--     Claim: a user at the monthly cap may claim up to 50 a day while the bank has Coins.
--   * Goods: TEST goods priced at 100 Coins per US$1 so they are reachable at 350 a month
--     (about US$3.50 a month): small items in 1-4 months, the US$50 items in about 14.
-- Rollback: re-apply 033's coin_daily_cap/xp_award/bank_roll/coin_bank_status; delete TEST offers.

create or replace function private.coin_month_cap() returns int
language sql immutable as $$ select 350 $$;
drop function private.coin_daily_cap();

-- December's roll-up happens on 1 January; the seed row must precede it.
update public.coin_bank_days set day = date '2026-11-30' where day = date '2026-12-11' and unused = 0;

create or replace function private.xp_award(p_user uuid, p_event text, p_rule text, p_uid text,
                                            p_units integer, p_capped boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  r         public.xp_rules;
  pts       int;
  used      int;
  used_all  int;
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
     where user_id = p_user and awarded_at >= date_trunc('month', now())
       and event in ('task_done', 'habit_checkin', 'focus', 'goal_complete');
    pts := least(pts, private.coin_month_cap() - used_all);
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

-- Finalise every finished month; rows are keyed by the month's first day.
create or replace function private.bank_roll() returns void
language plpgsql security definer set search_path = '' as $$
declare d date; cur date := date_trunc('month', now() at time zone 'utc')::date;
begin
  perform pg_advisory_xact_lock(hashtext('coin_bank'));
  select (date_trunc('month', max(day)) + interval '1 month')::date into d from public.coin_bank_days;
  while d < cur loop
    insert into public.coin_bank_days (day, unused, contributors)
    select d, coalesce(sum(greatest(private.coin_month_cap() - e, 0)), 0)::int, count(*)::int
      from (select user_id, sum(points)::int e from public.xp_ledger
             where event in ('task_done', 'habit_checkin', 'focus', 'goal_complete')
               and awarded_at >= d and awarded_at < d + interval '1 month'
             group by user_id having sum(points) > 0) x;
    d := (d + interval '1 month')::date;
  end loop;
end $$;

create or replace function public.coin_bank_status() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid     uuid := auth.uid();
  earned  int; claimed int; bal int; why text;
begin
  if uid is null then raise exception 'not_signed_in'; end if;
  perform private.bank_roll();
  select coalesce(sum(points), 0) into earned from public.xp_ledger
   where user_id = uid and awarded_at >= date_trunc('month', now())
     and event in ('task_done', 'habit_checkin', 'focus', 'goal_complete');
  select coalesce(sum(points), 0) into claimed from public.xp_ledger
   where user_id = uid and awarded_at >= date_trunc('day', now()) and event = 'bank_claim';
  bal := private.bank_balance();
  why := case when not private.has_pro(uid) then 'pro_required'
              when earned < private.coin_month_cap() then 'cap_not_reached'
              when claimed >= 50 then 'daily_claim_limit'
              when bal <= 0 then 'bank_empty' end;
  return jsonb_build_object('balance', bal, 'earned_month', earned, 'cap', private.coin_month_cap(),
                            'claimed_today', claimed, 'claim_limit', 50,
                            'can_claim', why is null, 'reason', why);
end $$;

revoke all on function private.bank_roll(), private.coin_month_cap() from public, anon, authenticated;
revoke all on function public.coin_bank_status() from public, anon;
grant execute on function public.coin_bank_status() to authenticated;

-- ── Goods (all TEST: not real products; no real merchant) ───────────────────
-- Categories map habit categories to goods; planning and focus had none.
insert into public.offer_categories (id, label, habit_categories, sort)
values ('planning_focus', 'Planning & focus', array['plan', 'focus'], 8) on conflict (id) do nothing;
update public.offers set rp_cost = case title
  when 'TEST – Running socks'  then 600
  when 'TEST – Paperback book' then 800
  when 'TEST – Water bottle'   then 1200
  when 'TEST – Yoga mat'       then 2000
  when 'TEST – Running shoes'  then 5000
  when 'TEST – Smart watch'    then 6000
  else rp_cost end
where title like 'TEST – %';

with src as (select * from public.offers where title = 'TEST – Yoga mat' limit 1),
goods(title, cost, category) as (values
  ('Habit planner notebook',   500,  'planning_focus'),        -- plan habit, Q2 tasks
  ('Jump rope',                800,  'fitness_equipment'),  -- run / cycle cardio
  ('Resistance bands set',    1000,  'fitness_equipment'),  -- strength
  ('Focus timer',             1500,  'planning_focus'),           -- focus sessions
  ('Foam roller',             1800,  'fitness_equipment'),  -- stretch
  ('Meditation cushion',      2000,  'wellbeing'),       -- mind habit
  ('Desk reading lamp',       2200,  'learning'),        -- read / study
  ('Bike light set',          2500,  'cycling'),         -- cycle
  ('Dumbbell pair',           3000,  'fitness_equipment')),
ins as (
  insert into public.offers (merchant_id, title, description, discount_label, rp_cost, valid_from, valid_to,
                             active, offer_type, category, fulfilment, funding_source, terms, instructions, disclosure)
  select s.merchant_id, 'TEST – ' || g.title, 'Test item – not a real product.', s.discount_label, g.cost,
         s.valid_from, s.valid_to, s.active, s.offer_type, g.category, s.fulfilment, s.funding_source,
         s.terms, s.instructions, s.disclosure
    from src s, goods g
  returning id, title)
insert into public.voucher_codes (offer_id, code)
select ins.id, 'TEST-' || upper(left(regexp_replace(ins.title, '[^A-Za-z]', '', 'g'), 8)) || '-' || lpad(n::text, 4, '0')
  from ins, generate_series(1, 50) n;
