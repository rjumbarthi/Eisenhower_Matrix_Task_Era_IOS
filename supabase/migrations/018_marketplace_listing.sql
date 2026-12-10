-- 018_marketplace_listing.sql — B4: marketplace listing schema (extends 014/015).
-- Still ships DARK (app_flags.rewards = false). No merchants or offers are
-- created here; offer_categories are taxonomy only.
--
-- * offers gain type, category, prices, inventory, fulfilment, regions,
--   terms/instructions/disclosure, eligibility and funding. Constraints make
--   the honest-listing rules impossible to break from the dashboard:
--   sponsored/affiliate need a disclosure, a funded claim is the only thing
--   that can cost 0, user_paid needs a price, retail price ≥ user price.
-- * voucher_codes.expires_at — expired codes are never issued.
-- * redemptions.status — only moves forward (trigger), never back.
-- * redeem_offer(p_offer, p_idempotency_key, p_region default null) adds:
--   region, eligibility (recent challenge award), inventory_total under the
--   existing offer row lock (so parallel redeems can't oversell), expiry skip.
--   ponytail: region is the device's self-declared country; switch to store /
--   billing region if a merchant contract requires verified geography.
--
-- Rollback:
--   drop function public.redeem_offer(uuid, text, text);
--   (re-create the 014 redeem_offer)
--   drop trigger redemptions_status_forward on public.redemptions;
--   drop function private.redemption_status_forward();
--   alter table public.redemptions drop column status;
--   alter table public.voucher_codes drop column expires_at;
--   alter table public.offers drop column offer_type, ... (all columns below);
--   drop table public.offer_categories;

create table public.offer_categories (
  id               text primary key,
  label            text not null,
  habit_categories text[] not null default '{}',   -- habit_categories.id → "For your habits"
  sort             int  not null default 0
);
insert into public.offer_categories (id, label, habit_categories, sort) values
  ('walking_running',    'Walking & running',  '{walk,run,jog}',              1),
  ('fitness_equipment',  'Fitness equipment',  '{gym,strength,yoga,stretch}', 2),
  ('cycling',            'Cycling',            '{cycle}',                     3),
  ('fitness_tech',       'Fitness tech',       '{walk,run,jog,cycle,gym}',    4),
  ('fitness_essentials', 'Fitness essentials', '{walk,run,jog,cycle,gym,strength,yoga}', 5),
  ('learning',           'Books & learning',   '{read,study,skill,language,prof_dev}', 6),
  ('wellbeing',          'Wellbeing',          '{meditate,journal,sleep}',    7),
  ('other',              'Other',              '{}',                          99);
alter table public.offer_categories enable row level security;
create policy "read offer categories" on public.offer_categories for select to authenticated using (true);
revoke all on public.offer_categories from anon, authenticated;
grant select on public.offer_categories to authenticated;

alter table public.offers
  add column offer_type      text not null default 'discount'
    check (offer_type in ('discount', 'affiliate', 'sponsored', 'funded_claim', 'user_paid')),
  add column category        text not null default 'other' references public.offer_categories (id),
  add column image_url       text check (image_url is null or image_url like 'https://%'),
  add column retail_price    numeric(12, 2) check (retail_price is null or retail_price > 0),
  add column user_price      numeric(12, 2) check (user_price is null or user_price >= 0),
  add column currency        char(3) check (currency is null or currency ~ '^[A-Z]{3}$'),
  add column discount_value  numeric(12, 2) check (discount_value is null or discount_value > 0),
  add column discount_kind   text check (discount_kind is null or discount_kind in ('pct', 'fixed')),
  add column inventory_total int check (inventory_total is null or inventory_total > 0),
  add column fulfilment      text not null default 'merchant_code'
    check (fulfilment in ('merchant_code', 'merchant_ships')),
  add column regions         text[] not null default '{}',   -- empty = everywhere; ISO 3166-1 alpha-2
  add column terms           text,
  add column instructions    text,
  add column disclosure      text,
  add column eligibility     jsonb,
  add column funding_source  text not null default 'merchant'
    check (funding_source in ('merchant', 'sponsor', 'affiliate', 'taskera')),
  add column funding_ref     text,
  add constraint offers_disclosure_required
    check (offer_type not in ('sponsored', 'affiliate') or coalesce(length(trim(disclosure)), 0) > 0),
  add constraint offers_affiliate_has_url
    check ((offer_type = 'affiliate') = (affiliate_url is not null)),
  add constraint offers_only_funded_claims_are_free
    check (user_price is distinct from 0 or offer_type = 'funded_claim'),
  add constraint offers_funded_claim_is_free
    check (offer_type <> 'funded_claim' or user_price = 0),
  add constraint offers_user_paid_has_price
    check (offer_type <> 'user_paid' or (user_price > 0 and currency is not null)),
  add constraint offers_prices_have_currency
    check ((retail_price is null and user_price is null) or currency is not null),
  add constraint offers_retail_not_below_user
    check (retail_price is null or user_price is null or retail_price >= user_price),
  add constraint offers_discount_pair
    check ((discount_value is null) = (discount_kind is null)
           and (discount_kind is distinct from 'pct' or discount_value <= 100)),
  add constraint offers_regions_iso
    check (array_to_string(regions, ',') ~ '^([A-Z]{2}(,[A-Z]{2})*)?$'),
  add constraint offers_eligibility_shape
    check (eligibility is null or (
      eligibility ? 'challenge' and eligibility ? 'completed_in_days'
      and eligibility->>'challenge' in ('fitness', 'tasks', 'any')
      and jsonb_typeof(eligibility->'completed_in_days') = 'number'
      and eligibility - 'challenge' - 'completed_in_days' = '{}'::jsonb));

alter table public.voucher_codes add column expires_at timestamptz;
drop index public.voucher_codes_available;
create index voucher_codes_available on public.voucher_codes (offer_id, expires_at) where status = 'available';

alter table public.redemptions add column status text not null default 'unlocked'
  check (status in ('unlocked', 'claimed', 'delivered', 'redeemed', 'expired'));

create function private.redemption_status_forward()
returns trigger language plpgsql set search_path = '' as $$
declare
  ord constant text[] := array['unlocked', 'claimed', 'delivered', 'redeemed'];
begin
  if new.status = old.status then return new; end if;
  -- 'expired' is terminal and reachable from any not-yet-redeemed state.
  if old.status in ('redeemed', 'expired')
     or (new.status <> 'expired' and array_position(ord, new.status) < array_position(ord, old.status)) then
    raise exception 'redemption_status_backwards: % -> %', old.status, new.status;
  end if;
  return new;
end $$;
create trigger redemptions_status_forward before update of status on public.redemptions
  for each row execute function private.redemption_status_forward();
revoke all on function private.redemption_status_forward() from public;

drop function public.redeem_offer(uuid, text);
create function public.redeem_offer(p_offer uuid, p_idempotency_key text, p_region text default null)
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

  select balance into bal from public.user_rp where user_id = uid for update;
  if coalesce(bal, 0) < o.rp_cost then raise exception 'insufficient_rp'; end if;

  select * into v from public.voucher_codes
   where offer_id = p_offer and status = 'available' and (expires_at is null or expires_at > now())
   order by expires_at nulls last, id limit 1 for update skip locked;
  if not found then raise exception 'sold_out'; end if;

  update public.voucher_codes set status = 'issued', issued_to = uid, issued_at = now() where id = v.id;
  update public.user_rp set balance = balance - o.rp_cost, updated_at = now() where user_id = uid;
  insert into public.redemptions (user_id, offer_id, voucher_id, code, rp_cost, idempotency_key)
  values (uid, p_offer, v.id, v.code, o.rp_cost, p_idempotency_key)
  returning id into rid;
  insert into public.rp_ledger (user_id, delta, reason, idempotency_key, details)
  values (uid, -o.rp_cost, 'redemption', 'redeem:' || rid,
          jsonb_build_object('offer', p_offer, 'redemption', rid));

  return jsonb_build_object('redemption_id', rid, 'code', v.code, 'expires_at', v.expires_at, 'replayed', false);
end $$;

revoke all on function public.redeem_offer(uuid, text, text) from public, anon;
grant execute on function public.redeem_offer(uuid, text, text) to authenticated;
