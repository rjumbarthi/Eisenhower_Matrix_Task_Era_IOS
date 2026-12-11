-- 023: the rewards store is paid in XP (owner decision, 2026-12-11).
--
-- * Claiming subtracts the price from user_xp.total_xp, so the level can drop.
--   The spend is an xp_ledger row with event 'redeem' and negative points.
-- * private.xp_adjust(user, delta, reason, ticket): SQL editor / service role
--   only. ±XP correction or test grant, ledger event 'adjust', audited. The
--   ticket is the idempotency key per user: re-running it fails, never
--   double-applies.
-- * user_skill_xp leaves out 'redeem' and 'adjust' rows: skill bars show XP
--   earned per skill and never go negative; only the total (level) moves.
-- * offers.rp_cost and redemptions.rp_cost now hold the price in XP. Column
--   names are kept so the client, community feed and audit stay unchanged.
-- * RP is still earned by weekly challenges; the store no longer spends it.
--
-- Rollback:
--   delete from public.xp_ledger where event in ('redeem', 'adjust');  (fix user_xp totals by hand first)
--   alter table public.xp_ledger drop constraint xp_ledger_points_sign,
--     add constraint xp_ledger_points_check check (points > 0);
--   delete from public.xp_rules where rule_id in ('redeem', 'adjust');
--   drop function private.xp_adjust(uuid, int, text, text);
--   (re-run the 013 user_skill_xp view and the 018 redeem_offer)

insert into public.xp_rules (rule_id, event, points, daily_cap, active) values
  ('redeem', 'redeem', 0, null, false),   -- never awarded by the sync trigger
  ('adjust', 'adjust', 0, null, false)
on conflict (rule_id) do nothing;

alter table public.xp_ledger drop constraint xp_ledger_points_check,
  add constraint xp_ledger_points_sign
    check (points > 0 or (points < 0 and event in ('redeem', 'adjust')));

create or replace view public.user_skill_xp with (security_invoker = true) as
select user_id,
       case rule_id
         when 'task_done_q2'  then 'planning'      -- important, not urgent
         when 'habit_checkin' then 'consistency'
         when 'focus_minute'  then 'focus'
         when 'goal_complete' then 'achievement'
         else 'execution'                          -- every other task_done
       end as skill,
       sum(points)::bigint as xp
  from public.xp_ledger
 where event not in ('redeem', 'adjust')
 group by 1, 2;

create function private.xp_adjust(p_user uuid, p_delta int, p_reason text, p_ticket text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  bal bigint;
begin
  if p_delta is null or p_delta = 0 or abs(p_delta) > 10000 then raise exception 'bad_delta'; end if;
  if coalesce(btrim(p_reason), '') = '' or coalesce(btrim(p_ticket), '') = '' then
    raise exception 'reason_and_ticket_required';
  end if;
  insert into public.user_xp (user_id) values (p_user) on conflict do nothing;
  select total_xp into bal from public.user_xp where user_id = p_user for update;
  if bal + p_delta < 0 then raise exception 'insufficient_xp'; end if;
  insert into public.xp_ledger (user_id, event, rule_id, source_uid, points)
  values (p_user, 'adjust', 'adjust', 'adjust:' || btrim(p_ticket), p_delta);
  update public.user_xp set total_xp = total_xp + p_delta, updated_at = now()
   where user_id = p_user returning total_xp into bal;
  insert into public.audit_log (actor, actor_role, tbl, op, row_key, new_row, note)
  values (auth.uid(), private.audit_actor_role(), 'user_xp', 'xp_adjust', p_user::text,
          jsonb_build_object('delta', p_delta, 'total_xp', bal, 'ticket', btrim(p_ticket)), btrim(p_reason));
  return bal;
end $$;
revoke all on function private.xp_adjust(uuid, int, text, text) from public, anon, authenticated;

create or replace function public.redeem_offer(p_offer uuid, p_idempotency_key text, p_region text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  uid  uuid := auth.uid();
  o    public.offers;
  prev public.redemptions;
  bal  bigint;
  v    public.voucher_codes;
  rid  uuid;
begin
  if uid is null then raise exception 'not_signed_in'; end if;
  if p_idempotency_key is null or length(p_idempotency_key) not between 8 and 100 then
    raise exception 'bad_idempotency_key';
  end if;
  if not coalesce((select enabled from public.app_flags where key = 'rewards'), false) then
    raise exception 'rewards_disabled';
  end if;
  if (select created_at from auth.users where id = uid) > now() - interval '7 days' then
    raise exception 'account_too_new';
  end if;

  select * into prev from public.redemptions where user_id = uid and idempotency_key = p_idempotency_key;
  if found then
    return jsonb_build_object('redemption_id', prev.id, 'code', prev.code, 'replayed', true);
  end if;

  -- Row lock serialises every redeem of this offer: inventory can't oversell.
  select * into o from public.offers where id = p_offer for update;
  if not found or not o.active or now() not between o.valid_from and o.valid_to
     or o.affiliate_url is not null
     or not exists (select 1 from public.merchants m where m.id = o.merchant_id and m.active) then
    raise exception 'offer_unavailable';
  end if;
  if cardinality(o.regions) > 0 and (p_region is null or not upper(p_region) = any (o.regions)) then
    raise exception 'region_unavailable';
  end if;
  if o.eligibility is not null and not exists (
       select 1 from public.rp_ledger l
        where l.user_id = uid and l.reason = 'challenge' and l.delta > 0
          and (o.eligibility->>'challenge' = 'any' or l.details->>'challenge' = o.eligibility->>'challenge')
          and l.created_at > now() - make_interval(days => (o.eligibility->>'completed_in_days')::int)) then
    raise exception 'not_eligible';
  end if;
  if exists (select 1 from public.redemptions where user_id = uid and offer_id = p_offer) then
    raise exception 'already_redeemed';
  end if;
  if o.inventory_total is not null
     and (select count(*) from public.redemptions where offer_id = p_offer) >= o.inventory_total then
    raise exception 'sold_out';
  end if;

  select total_xp into bal from public.user_xp where user_id = uid for update;
  if coalesce(bal, 0) < o.rp_cost then raise exception 'insufficient_xp'; end if;

  select * into v from public.voucher_codes
   where offer_id = p_offer and status = 'available' and (expires_at is null or expires_at > now())
   order by expires_at nulls last, id limit 1 for update skip locked;
  if not found then raise exception 'sold_out'; end if;

  update public.voucher_codes set status = 'issued', issued_to = uid, issued_at = now() where id = v.id;
  update public.user_xp set total_xp = total_xp - o.rp_cost, updated_at = now() where user_id = uid;
  insert into public.redemptions (user_id, offer_id, voucher_id, code, rp_cost, idempotency_key)
  values (uid, p_offer, v.id, v.code, o.rp_cost, p_idempotency_key)
  returning id into rid;
  insert into public.xp_ledger (user_id, event, rule_id, source_uid, points)
  values (uid, 'redeem', 'redeem', 'redeem:' || rid, -o.rp_cost);

  return jsonb_build_object('redemption_id', rid, 'code', v.code, 'expires_at', v.expires_at, 'replayed', false);
end $$;
