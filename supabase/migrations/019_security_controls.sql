-- 019_security_controls.sql — Revision B6: security controls for rewards.
-- Design: docs/taskera/security/rewards-threat-model.md T12, T13, T22, T31.
-- Requires 018 (audits offer_categories).
--
-- * audit_log: append-only, server-only. Row triggers on merchants, offers,
--   offer_categories, voucher_codes, app_flags, rp_rules record who changed
--   what. Voucher code text is never copied into the log. Routine voucher
--   issuance (available → issued, done by redeem_offer) is not logged: the
--   redemptions table already records it.
-- * rp_ledger: UPDATE is refused (append-only). A manual DELETE is logged;
--   deletes cascading from account deletion are not (pg_trigger_depth > 1),
--   so a deleted user's history is not kept in the audit log.
-- * private.rp_adjust: the only supported way to correct a balance. SQL
--   editor / service role only. Writes a 'correction' ledger row (visible to
--   the user, so p_reason must be user-readable) plus an audit row. The ticket
--   id is the idempotency key: re-running the same ticket fails, never
--   double-applies.
-- * open_affiliate_offer: at most 30 new clicks per user per hour
--   (re-taps within 10 min reuse the click and don't count) → 'rate_limited'.
-- * risk_flags 'tz_jump': habit logs carry local midnight, so their offset
--   from UTC midnight is the device timezone. If logs first seen in the last
--   7 days span more than 14 h of offsets, flag the user once per week.
--   Flag only, nothing is blocked; reviewed by hand before honouring rewards.
--   ponytail: offsets −12..−10 h read as +12..+14 h (mod-24 ambiguity), so a
--   few Pacific-island jumps are under-counted. Store a real tz in profile if
--   that ever matters.
-- * share_claim rate limit lands with share_claim itself (B7).
--
-- Rollback:
--   drop trigger tz_watch on public.sync_items; drop function private.tz_watch_on_sync(), private.tz_offset_min(bigint);
--   drop table public.risk_flags;
--   (re-run the open_affiliate_offer definition from 015)
--   drop function private.rp_adjust(uuid, int, text, text);
--   drop trigger rp_ledger_no_update on public.rp_ledger; drop trigger rp_ledger_audit_delete on public.rp_ledger;
--   drop function private.rp_ledger_no_update(), private.rp_ledger_audit_delete();
--   drop trigger audit on public.merchants; (same for offers, offer_categories, voucher_codes, app_flags, rp_rules)
--   drop trigger audit_insert_delete on public.voucher_codes;
--   drop function private.audit_row(), private.audit_actor_role(), private.audit_log_immutable();
--   drop table public.audit_log;

-- ── Audit log ────────────────────────────────────────────────────────────────
create table public.audit_log (
  id         bigint generated always as identity primary key,
  at         timestamptz not null default now(),
  actor      uuid,                 -- auth.uid() when the change came through the API
  actor_role text not null,        -- JWT role (service_role, authenticated) or DB session user
  tbl        text not null,
  op         text not null,
  row_key    text,
  old_row    jsonb,
  new_row    jsonb,
  note       text
);
create index audit_log_tbl_at on public.audit_log (tbl, at desc);
alter table public.audit_log enable row level security;   -- no policy: server-only
revoke all on public.audit_log from anon, authenticated;

create function private.audit_log_immutable() returns trigger
language plpgsql set search_path = '' as $$
begin
  raise exception 'audit_log is append-only';
end $$;
create trigger audit_log_immutable before update or delete on public.audit_log
  for each row execute function private.audit_log_immutable();

create function private.audit_actor_role() returns text
language sql stable set search_path = '' as $$
  select coalesce(
    nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role',
    session_user::text)
$$;

create function private.audit_row() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  o jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) - 'code' end;
  n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) - 'code' end;
  k jsonb := coalesce(n, o);
begin
  insert into public.audit_log (actor, actor_role, tbl, op, row_key, old_row, new_row)
  values (auth.uid(), private.audit_actor_role(), tg_table_name, tg_op,
          coalesce(k ->> 'id', k ->> 'key', k ->> 'rule_id'), o, n);
  return null;
end $$;

create trigger audit after insert or update or delete on public.merchants
  for each row execute function private.audit_row();
create trigger audit after insert or update or delete on public.offers
  for each row execute function private.audit_row();
create trigger audit after insert or update or delete on public.offer_categories
  for each row execute function private.audit_row();
create trigger audit after insert or update or delete on public.app_flags
  for each row execute function private.audit_row();
create trigger audit after insert or update or delete on public.rp_rules
  for each row execute function private.audit_row();
create trigger audit_insert_delete after insert or delete on public.voucher_codes
  for each row execute function private.audit_row();
create trigger audit after update on public.voucher_codes
  for each row when (not (old.status = 'available' and new.status = 'issued'))
  execute function private.audit_row();

-- ── RP ledger: append-only ───────────────────────────────────────────────────
create function private.rp_ledger_no_update() returns trigger
language plpgsql set search_path = '' as $$
begin
  raise exception 'rp_ledger is append-only; use private.rp_adjust';
end $$;
create trigger rp_ledger_no_update before update on public.rp_ledger
  for each row execute function private.rp_ledger_no_update();

create function private.rp_ledger_audit_delete() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if pg_trigger_depth() = 1 then   -- direct DELETE, not an account-deletion cascade
    insert into public.audit_log (actor, actor_role, tbl, op, row_key, old_row)
    values (auth.uid(), private.audit_actor_role(), 'rp_ledger', 'DELETE', old.id::text, to_jsonb(old));
  end if;
  return null;
end $$;
create trigger rp_ledger_audit_delete after delete on public.rp_ledger
  for each row execute function private.rp_ledger_audit_delete();

-- ── Support corrections ──────────────────────────────────────────────────────
create function private.rp_adjust(p_user uuid, p_delta int, p_reason text, p_ticket text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  bal bigint;
begin
  if p_delta is null or p_delta = 0 or abs(p_delta) > 10000 then raise exception 'bad_delta'; end if;
  if coalesce(btrim(p_reason), '') = '' or coalesce(btrim(p_ticket), '') = '' then
    raise exception 'reason_and_ticket_required';
  end if;
  insert into public.user_rp (user_id) values (p_user) on conflict do nothing;
  select balance into bal from public.user_rp where user_id = p_user for update;
  if bal + p_delta < 0 then raise exception 'insufficient_rp'; end if;
  insert into public.rp_ledger (user_id, delta, reason, idempotency_key, details)
  values (p_user, p_delta, 'correction', 'adjust:' || btrim(p_ticket),
          jsonb_build_object('ticket', btrim(p_ticket), 'note', btrim(p_reason)));
  update public.user_rp set balance = balance + p_delta, updated_at = now()
   where user_id = p_user returning balance into bal;
  insert into public.audit_log (actor, actor_role, tbl, op, row_key, new_row, note)
  values (auth.uid(), private.audit_actor_role(), 'user_rp', 'rp_adjust', p_user::text,
          jsonb_build_object('delta', p_delta, 'balance', bal, 'ticket', btrim(p_ticket)), btrim(p_reason));
  return bal;
end $$;

-- ── Affiliate click rate limit ───────────────────────────────────────────────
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
    if (select count(*) from public.offer_clicks
         where user_id = uid and created_at > now() - interval '1 hour') >= 30 then
      raise exception 'rate_limited';
    end if;
    insert into public.offer_clicks (user_id, offer_id) values (uid, p_offer) returning id into cid;
  end if;
  return o.affiliate_url || case when o.affiliate_url like '%?%' then '&' else '?' end || 'subid=' || cid;
end $$;

-- ── Timezone-jump flag ───────────────────────────────────────────────────────
create table public.risk_flags (
  id           bigint generated always as identity primary key,
  user_id      uuid not null references auth.users (id) on delete cascade,
  flag         text not null check (flag in ('tz_jump')),
  period_start date not null,
  details      jsonb,
  created_at   timestamptz not null default now(),
  unique (user_id, flag, period_start)
);
alter table public.risk_flags enable row level security;   -- no policy: server-only
revoke all on public.risk_flags from anon, authenticated;

-- Device UTC offset in minutes from a local-midnight epoch (east positive).
create function private.tz_offset_min(p_midnight bigint) returns int
language sql immutable set search_path = '' as $$
  select case when r > 840 then r - 1440 else r end
    from (select ((((-p_midnight) % 86400) + 86400) % 86400 / 60)::int as r) x
$$;

-- Statement-level: one scan per user per sync batch, not one per row
-- (a first sync can push thousands of logs).
create function private.tz_watch_on_sync() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  u uuid; mn int; mx int;
begin
  for u in select distinct n.user_id from new_rows n where n.kind = 'habit_logs' loop
    select min(private.tz_offset_min((s.data->>'log_date')::bigint)),
           max(private.tz_offset_min((s.data->>'log_date')::bigint))
      into mn, mx
      from public.sync_items s
     where s.user_id = u and s.kind = 'habit_logs'
       and s.first_seen_at > now() - interval '7 days'
       and s.data ? 'log_date';
    if mx - mn > 840 then
      insert into public.risk_flags (user_id, flag, period_start, details)
      values (u, 'tz_jump', date_trunc('week', now())::date,
              jsonb_build_object('min_offset_min', mn, 'max_offset_min', mx))
      on conflict do nothing;
    end if;
  end loop;
  return null;
exception when others then
  raise warning 'tz_watch_on_sync skipped: %', sqlerrm;  -- never block sync
  return null;
end $$;

create trigger tz_watch after insert on public.sync_items
  referencing new table as new_rows
  for each statement execute function private.tz_watch_on_sync();

revoke all on all functions in schema private from public, anon, authenticated;
grant execute on function private.rp_adjust(uuid, int, text, text) to service_role;
