-- 030: three plans (owner decision 2026-12-12): Free (no row / inactive),
-- Basic (paid, no ads) and Pro (everything + Coins + marketplace).
-- * pro_entitlements.plan: 'basic' | 'pro'. Existing rows were all bought as
--   Pro, so the default is 'pro'. validate-purchase sets it from the product id
--   the store verified; razorpay-webhook always sells Pro.
-- * private.has_pro now also requires plan = 'pro', so a Basic subscription
--   never passes a Pro check (redeem_offer, and everything added later).
--
-- Rollback: re-create has_pro without the plan test;
--           alter table public.pro_entitlements drop column plan;

alter table public.pro_entitlements
  add column plan text not null default 'pro' check (plan in ('basic', 'pro'));

create or replace function private.has_pro(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((
    select is_pro
       and plan = 'pro'
       and status in ('active', 'cancelled', 'grace_period', 'billing_retry')
       and (current_period_end is null or current_period_end > now())
      from public.pro_entitlements where user_id = p_user), false)
$$;
