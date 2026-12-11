-- 024: claiming goods with XP needs the Pro plan (owner decision,
-- 2026-12-11). Everything else (tasks, habits, calendar, notes, focus) is the
-- free "Basic" plan. Browsing the store and opening affiliate deals stay open.
--
-- * private.has_pro(uid) mirrors grantsPro() in supabase/functions/_shared/pro.ts
--   and ProEntitlement.isActive in the app. Keep the three in step.
-- * redeem_offer raises 'pro_required' right after the account-age check.
--
-- Rollback: re-run the 023 redeem_offer; drop function private.has_pro(uuid);

create function private.has_pro(p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((
    select is_pro
       and status in ('active', 'cancelled', 'grace_period', 'billing_retry')
       and (current_period_end is null or current_period_end > now())
      from public.pro_entitlements where user_id = p_user), false)
$$;
revoke all on function private.has_pro(uuid) from public, anon, authenticated;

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
  if not private.has_pro(uid) then raise exception 'pro_required'; end if;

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
