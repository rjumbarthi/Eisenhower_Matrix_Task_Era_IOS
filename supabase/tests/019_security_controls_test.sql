-- Tests for 019_security_controls.sql (one block per control).
-- Run in the SQL editor AFTER 018, 019 and 021 are applied (or paste the
-- migrations above this in one run to rehearse them). It always ends with
-- an exception, so every write below is rolled back.
-- Expected result: ERROR "ALL 019 CHECKS PASSED". Any other error names the
-- failing check.
do $$
declare
  u   uuid := gen_random_uuid();
  m   uuid;
  o   uuid;
  bal bigint;
  n   int;
  ok  boolean;
begin
  insert into auth.users (id, aud, role, email, created_at, updated_at)
  values (u, 'authenticated', 'authenticated', u || '@test.invalid', now() - interval '30 days', now());

  -- T22 offset maths: IST +5:30, New York −5:00, UTC.
  if private.tz_offset_min(extract(epoch from timestamptz '2026-12-09 18:30Z')::bigint) <> 330
     or private.tz_offset_min(extract(epoch from timestamptz '2026-12-10 05:00Z')::bigint) <> -300
     or private.tz_offset_min(extract(epoch from timestamptz '2026-12-10 00:00Z')::bigint) <> 0 then
    raise exception 'FAIL tz_offset_min';
  end if;

  -- T12 audit: a flag change is logged with the old and new row.
  update public.app_flags set enabled = true where key = 'rewards';
  if not exists (select 1 from public.audit_log where tbl = 'app_flags' and op = 'UPDATE'
                   and row_key = 'rewards' and at = now()) then
    raise exception 'FAIL audit app_flags';
  end if;

  -- T12 audit: voucher code text never reaches the log.
  insert into public.merchants (name) values ('TEST MERCHANT') returning id into m;
  insert into public.offers (merchant_id, title, discount_label, rp_cost, valid_to,
                             offer_type, affiliate_url, disclosure)
  values (m, 'TEST', 'test', 1, now() + interval '1 day',
          'affiliate', 'https://example.com/x', 'TaskEra may earn a commission.')
  returning id into o;
  insert into public.voucher_codes (offer_id, code) values (o, 'SECRET-TEST-CODE');
  if exists (select 1 from public.audit_log where at = now() and new_row::text like '%SECRET-TEST-CODE%') then
    raise exception 'FAIL audit leaks voucher code';
  end if;
  if (select count(*) from public.audit_log where at = now() and tbl in ('merchants', 'offers', 'voucher_codes')) < 3 then
    raise exception 'FAIL audit listing inserts';
  end if;

  -- audit_log itself is append-only.
  ok := false;
  begin
    delete from public.audit_log where at = now();
  exception when others then ok := sqlerrm like '%append-only%';
  end;
  if not ok then raise exception 'FAIL audit_log deletable'; end if;

  -- T31 rp_adjust: credits, logs, refuses replay and overdraft.
  bal := private.rp_adjust(u, 25, 'Missing challenge points restored.', 'TEST-1');
  if bal <> (select balance from public.user_rp where user_id = u)
     or not exists (select 1 from public.rp_ledger where user_id = u and idempotency_key = 'adjust:TEST-1'
                      and reason = 'correction' and delta = 25)
     or not exists (select 1 from public.audit_log where op = 'rp_adjust' and row_key = u::text and at = now()) then
    raise exception 'FAIL rp_adjust credit';
  end if;
  ok := false;
  begin perform private.rp_adjust(u, 25, 'again', 'TEST-1');
  exception when unique_violation then ok := true; end;
  if not ok then raise exception 'FAIL rp_adjust replay allowed'; end if;
  ok := false;
  begin perform private.rp_adjust(u, -(bal + 1)::int, 'too much', 'TEST-2');
  exception when others then ok := sqlerrm = 'insufficient_rp'; end;
  if not ok then raise exception 'FAIL rp_adjust overdraft allowed'; end if;
  ok := false;
  begin perform private.rp_adjust(u, 5, ' ', 'TEST-3');
  exception when others then ok := sqlerrm = 'reason_and_ticket_required'; end;
  if not ok then raise exception 'FAIL rp_adjust without reason'; end if;

  -- rp_ledger: UPDATE refused.
  ok := false;
  begin
    update public.rp_ledger set delta = 999 where user_id = u and idempotency_key = 'adjust:TEST-1';
  exception when others then ok := sqlerrm like '%append-only%';
  end;
  if not ok then raise exception 'FAIL rp_ledger updatable'; end if;

  -- rp_ledger: a direct DELETE is logged.
  delete from public.rp_ledger where user_id = u and idempotency_key = 'adjust:TEST-1';
  if not exists (select 1 from public.audit_log where tbl = 'rp_ledger' and op = 'DELETE' and at = now()) then
    raise exception 'FAIL rp_ledger delete not audited';
  end if;

  -- T13 rate limit: 30 clicks in the last hour → the 31st new click is refused.
  insert into public.offer_clicks (user_id, offer_id)
    select u, o from generate_series(1, 30);
  update public.offer_clicks set created_at = now() - interval '20 minutes' where user_id = u and offer_id = o;
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true);
  ok := false;
  begin perform public.open_affiliate_offer(o);
  exception when others then ok := sqlerrm = 'rate_limited'; end;
  if not ok then raise exception 'FAIL click rate limit'; end if;
  -- …and a re-tap inside 10 minutes still reuses the existing click.
  insert into public.offer_clicks (user_id, offer_id) values (u, o);
  if public.open_affiliate_offer(o) not like 'https://example.com/x?subid=%' then
    raise exception 'FAIL re-tap blocked by rate limit';
  end if;
  perform set_config('request.jwt.claims', '', true);

  -- T22 tz jump: logs from +10:00 (Sydney) and −8:00 (LA) in one week → one flag.
  insert into public.sync_items (user_id, uid, kind, data, updated_at) values
    (u, 'TEST-tz-1', 'habit_logs',
     jsonb_build_object('habit_id', 'TEST-h', 'log_date', extract(epoch from timestamptz '2026-12-09 14:00Z')::bigint), 0),
    (u, 'TEST-tz-2', 'habit_logs',
     jsonb_build_object('habit_id', 'TEST-h', 'log_date', extract(epoch from timestamptz '2026-12-10 08:00Z')::bigint), 0);
  select count(*) into n from public.risk_flags where user_id = u and flag = 'tz_jump';
  if n <> 1 then raise exception 'FAIL tz_jump flag count %', n; end if;

  -- Account deletion cascades the ledger without copying it into the audit
  -- log (021 fix).
  select count(*) into n from public.audit_log where tbl = 'rp_ledger' and op = 'DELETE' and at = now();
  perform private.rp_adjust(u, 5, 'Cascade test.', 'TEST-4');
  delete from auth.users where id = u;
  if exists (select 1 from public.rp_ledger where user_id = u)
     or (select count(*) from public.audit_log where tbl = 'rp_ledger' and op = 'DELETE' and at = now()) <> n then
    raise exception 'FAIL account deletion copied ledger into audit_log';
  end if;

  raise exception 'ALL 019 CHECKS PASSED';
end $$;
