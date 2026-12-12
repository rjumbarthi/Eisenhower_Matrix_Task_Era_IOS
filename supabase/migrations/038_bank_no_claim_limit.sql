-- 038: no claim limit (owner, 2026-12-12). A Pro member at the monthly cap claims the whole bank
-- balance, first come. 'claim_limit' stays in the status (= balance) so build 69 keeps parsing it.
-- Rollback: re-create public.coin_bank_status from 035 and public.claim_coin_bank from 033.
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
              when bal <= 0 then 'bank_empty' end;
  return jsonb_build_object('balance', bal, 'earned_month', earned, 'cap', private.coin_month_cap(),
                            'claimed_today', claimed, 'claim_limit', bal,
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
  amt := (s->>'balance')::int;
  select count(*) + 1 into n from public.xp_ledger
   where user_id = uid and event = 'bank_claim' and awarded_at >= date_trunc('day', now());
  insert into public.xp_ledger (user_id, event, rule_id, source_uid, points)
  values (uid, 'bank_claim', 'bank_claim', 'bank:' || (now() at time zone 'utc')::date || ':' || n, amt);
  insert into public.user_xp (user_id, total_xp) values (uid, amt)
  on conflict (user_id) do update
    set total_xp = public.user_xp.total_xp + excluded.total_xp, updated_at = now();
  return jsonb_build_object('claimed', amt, 'balance', 0);
end $$;
