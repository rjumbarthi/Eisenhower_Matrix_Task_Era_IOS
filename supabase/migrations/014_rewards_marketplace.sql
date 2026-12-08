-- 014_rewards_marketplace.sql — Phase 8: discount marketplace + redemption.
-- Ships DARK: app_flags.rewards = false. redeem_offer refuses while it's off,
-- and there are no merchants/offers until signed agreements exist.
--
-- * Clients can read active offers and their OWN redemptions. They cannot
--   read the voucher pool or write any table; the only write path is
--   redeem_offer(), one transaction:
--     flag on → account ≥ 7 days old → offer active & in date (row lock)
--     → idempotency replay → one per offer per user → balance ≥ cost (row
--     lock) → one voucher via FOR UPDATE SKIP LOCKED → debit ledger,
--     mark voucher issued, record redemption.
-- * Merchants get nothing from here: no user data leaves this schema.
-- * ponytail: codes rely on Supabase disk encryption + zero client grants;
--   add column encryption (Vault) if codes ever carry cash-like value.
--
-- Rollback:
--   drop function public.redeem_offer(uuid, text);
--   drop table public.redemptions, public.voucher_codes, public.offers, public.merchants;
--   delete from public.app_flags where key = 'rewards';

create table public.merchants (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  active     boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.offers (
  id             uuid primary key default gen_random_uuid(),
  merchant_id    uuid not null references public.merchants (id),
  title          text not null,
  description    text,
  discount_label text not null,                    -- e.g. '20% off'
  rp_cost        int  not null check (rp_cost > 0),
  valid_from     timestamptz not null default now(),
  valid_to       timestamptz not null,
  active         boolean not null default true,
  created_at     timestamptz not null default now(),
  check (valid_to > valid_from)
);

create table public.voucher_codes (
  id        bigint generated always as identity primary key,
  offer_id  uuid not null references public.offers (id),
  code      text not null,
  status    text not null default 'available' check (status in ('available', 'issued')),
  issued_to uuid references auth.users (id) on delete set null,
  issued_at timestamptz,
  unique (offer_id, code)
);
create index voucher_codes_available on public.voucher_codes (offer_id) where status = 'available';

create table public.redemptions (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid not null references auth.users (id) on delete cascade,
  offer_id        uuid not null references public.offers (id),
  voucher_id      bigint not null references public.voucher_codes (id),
  code            text not null,                    -- the user's own code
  rp_cost         int  not null,
  idempotency_key text not null,
  created_at      timestamptz not null default now(),
  unique (user_id, idempotency_key),
  unique (user_id, offer_id)                        -- one per offer per user
);

alter table public.merchants     enable row level security;
alter table public.offers        enable row level security;
alter table public.voucher_codes enable row level security;
alter table public.redemptions   enable row level security;
create policy "read active merchants" on public.merchants   for select to authenticated using (active);
create policy "read live offers"      on public.offers      for select to authenticated
  using (active and now() between valid_from and valid_to);
create policy "read own redemptions"  on public.redemptions for select to authenticated
  using ((select auth.uid()) = user_id);
-- voucher_codes: RLS on, no policy → unreadable by clients.
revoke all on public.merchants, public.offers, public.voucher_codes, public.redemptions from anon, authenticated;
grant select on public.merchants, public.offers, public.redemptions to authenticated;

insert into public.app_flags (key, enabled) values ('rewards', false)
  on conflict (key) do nothing;

create function public.redeem_offer(p_offer uuid, p_idempotency_key text)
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

  -- Replay of a request that already succeeded → same answer, no new debit.
  select * into prev from public.redemptions where user_id = uid and idempotency_key = p_idempotency_key;
  if found then
    return jsonb_build_object('redemption_id', prev.id, 'code', prev.code, 'replayed', true);
  end if;

  select * into o from public.offers where id = p_offer for update;
  if not found or not o.active or now() not between o.valid_from and o.valid_to
     or not exists (select 1 from public.merchants m where m.id = o.merchant_id and m.active) then
    raise exception 'offer_unavailable';
  end if;
  if exists (select 1 from public.redemptions where user_id = uid and offer_id = p_offer) then
    raise exception 'already_redeemed';
  end if;

  select balance into bal from public.user_rp where user_id = uid for update;
  if coalesce(bal, 0) < o.rp_cost then raise exception 'insufficient_rp'; end if;

  select * into v from public.voucher_codes
   where offer_id = p_offer and status = 'available'
   order by id limit 1 for update skip locked;
  if not found then raise exception 'sold_out'; end if;

  update public.voucher_codes set status = 'issued', issued_to = uid, issued_at = now() where id = v.id;
  update public.user_rp set balance = balance - o.rp_cost, updated_at = now() where user_id = uid;
  insert into public.redemptions (user_id, offer_id, voucher_id, code, rp_cost, idempotency_key)
  values (uid, p_offer, v.id, v.code, o.rp_cost, p_idempotency_key)
  returning id into rid;
  insert into public.rp_ledger (user_id, delta, reason, idempotency_key, details)
  values (uid, -o.rp_cost, 'redemption', 'redeem:' || rid,
          jsonb_build_object('offer', p_offer, 'redemption', rid));

  return jsonb_build_object('redemption_id', rid, 'code', v.code, 'replayed', false);
end $$;

revoke all on function public.redeem_offer(uuid, text) from public, anon;
grant execute on function public.redeem_offer(uuid, text) to authenticated;
