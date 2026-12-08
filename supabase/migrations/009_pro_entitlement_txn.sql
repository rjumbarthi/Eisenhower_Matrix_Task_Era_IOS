-- 009_pro_entitlement_txn.sql
-- Bind each store purchase to one account. validate-purchase records the
-- store transaction id (Apple originalTransactionId / Play purchase token)
-- and transfers Pro away from any other account holding the same purchase.
-- The partial unique index makes "one active holder per purchase" a database
-- guarantee, even if two validations race.
-- ADDITIVE ONLY: older app builds and the razorpay webhook are unaffected.
-- Rollback: drop index public.pro_entitlements_active_txn;
--           alter table public.pro_entitlements drop column store_txn_id;

alter table public.pro_entitlements
  add column if not exists store_txn_id text;

create unique index if not exists pro_entitlements_active_txn
  on public.pro_entitlements (store_txn_id)
  where is_pro and store_txn_id is not null;
