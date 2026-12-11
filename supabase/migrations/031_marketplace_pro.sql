-- 031: the reward marketplace is a Pro feature (owner decision 2026-12-12).
-- * Everyone signed in may still READ offers, so Free/Basic see locked previews.
-- * offers.affiliate_url is no longer readable by clients: a generated
--   is_affiliate flag replaces it, and open_affiliate_offer (now Pro-only)
--   is the only way to get the link. Builds before 1.0.9+68 select '*' and
--   lose the Rewards list until updated.
-- * Claims were already Pro-only (024 redeem_offer). Users keep reading
--   their own redemptions, so codes claimed while Pro stay usable after.
--
-- Rollback: grant select on public.offers to authenticated;
--   re-create open_affiliate_offer from 019 (no has_pro test);
--   alter table public.offers drop column is_affiliate;

alter table public.offers
  add column is_affiliate boolean generated always as (affiliate_url is not null) stored;

revoke select on public.offers from authenticated;
grant select (id, merchant_id, title, description, discount_label, rp_cost, valid_from, valid_to,
              active, created_at, is_affiliate, offer_type, category, image_url, retail_price,
              user_price, currency, discount_value, discount_kind, inventory_total, fulfilment,
              regions, terms, instructions, disclosure, eligibility, funding_source)
  on public.offers to authenticated;

create or replace function public.open_affiliate_offer(p_offer uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  o   public.offers;
  cid uuid;
begin
  if uid is null then raise exception 'not_signed_in'; end if;
  if not coalesce((select enabled from public.app_flags where key = 'rewards'), false) then
    raise exception 'rewards_disabled';
  end if;
  if not private.has_pro(uid) then raise exception 'pro_required'; end if;
  select * into o from public.offers where id = p_offer;
  if not found or o.affiliate_url is null or not o.active
     or now() not between o.valid_from and o.valid_to then
    raise exception 'offer_unavailable';
  end if;
  select id into cid from public.offer_clicks
   where user_id = uid and offer_id = p_offer and created_at > now() - interval '10 minutes'
   order by created_at desc limit 1;
  if cid is null then
    if (select count(*) from public.offer_clicks
         where user_id = uid and created_at > now() - interval '1 hour') >= 30 then
      raise exception 'rate_limited';
    end if;
    insert into public.offer_clicks (user_id, offer_id) values (uid, p_offer) returning id into cid;
  end if;
  return o.affiliate_url || case when o.affiliate_url like '%?%' then '&' else '?' end || 'subid=' || cid;
end $$;
