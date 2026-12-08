-- 015_affiliate_clicks.sql — Phase 9: affiliate offers + click attribution.
-- An offer with affiliate_url is a free partner deal (no RP, no voucher).
-- open_affiliate_offer() logs the click server-side and returns the link
-- with the click id as `subid`, which networks echo back in conversion
-- postbacks. Only the opaque click id leaves TaskEra: no user data.
--
-- ponytail: no postback receiver yet — its signature check depends on the
-- network chosen (Impact/CJ/...). Add an edge function matching subid →
-- offer_clicks once one is signed.
--
-- Rollback:
--   drop function public.open_affiliate_offer(uuid);
--   drop table public.offer_clicks;
--   alter table public.offers drop column affiliate_url;

alter table public.offers add column affiliate_url text
  check (affiliate_url is null or affiliate_url like 'https://%');

create table public.offer_clicks (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  offer_id   uuid not null references public.offers (id),
  created_at timestamptz not null default now()
);
create index offer_clicks_user_offer on public.offer_clicks (user_id, offer_id, created_at);
alter table public.offer_clicks enable row level security;   -- no policy: server-only
revoke all on public.offer_clicks from anon, authenticated;

create function public.open_affiliate_offer(p_offer uuid)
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
  select * into o from public.offers where id = p_offer;
  if not found or o.affiliate_url is null or not o.active
     or now() not between o.valid_from and o.valid_to then
    raise exception 'offer_unavailable';
  end if;
  -- Re-taps within 10 minutes reuse the click: one attribution, no inflation.
  select id into cid from public.offer_clicks
   where user_id = uid and offer_id = p_offer and created_at > now() - interval '10 minutes'
   order by created_at desc limit 1;
  if cid is null then
    insert into public.offer_clicks (user_id, offer_id) values (uid, p_offer) returning id into cid;
  end if;
  return o.affiliate_url || case when o.affiliate_url like '%?%' then '&' else '?' end || 'subid=' || cid;
end $$;

revoke all on function public.open_affiliate_offer(uuid) from public, anon;
grant execute on function public.open_affiliate_offer(uuid) to authenticated;
