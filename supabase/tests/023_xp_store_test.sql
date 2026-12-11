-- 023 XP store + 024 Pro-only claim checks. Throwaway user/offers; ends with an exception so
-- everything rolls back. Expect: "ALL 023 CHECKS PASSED: replay-blocked basic-refused lapsed-refused insufficient_xp neg-award-blocked".
do $$
declare
  u uuid := gen_random_uuid(); m uuid; o1 uuid; o2 uuid; r jsonb; t bigint; sk bigint; msg text := '';
begin
  insert into auth.users (id, email, created_at) values (u, 'xp023-' || u || '@test.invalid', now() - interval '30 days');
  insert into public.xp_ledger (user_id, event, rule_id, source_uid, points) values (u, 'habit_checkin', 'habit_checkin', 't1', 10);
  insert into public.user_xp (user_id, total_xp) values (u, 10);
  perform private.xp_adjust(u, 490, 'test grant', 'T-1');
  select total_xp into t from public.user_xp where user_id = u;
  if t <> 500 then raise exception 'FAIL grant %', t; end if;
  begin perform private.xp_adjust(u, 490, 'again', 'T-1'); raise exception 'FAIL replay allowed';
  exception when unique_violation then msg := msg || 'replay-blocked '; end;

  insert into public.merchants (name) values ('xp023 test') returning id into m;
  insert into public.offers (merchant_id, title, discount_label, rp_cost, valid_to) values (m, 'A', 'x', 200, now() + interval '1 day') returning id into o1;
  insert into public.offers (merchant_id, title, discount_label, rp_cost, valid_to) values (m, 'B', 'x', 400, now() + interval '1 day') returning id into o2;
  insert into public.voucher_codes (offer_id, code) values (o1, 'A1'), (o2, 'B1');

  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true);
  -- 024: Basic (no Pro row) and lapsed Pro are refused; active Pro may claim.
  begin perform public.redeem_offer(o1, 'key-xp023-0'); raise exception 'FAIL basic allowed';
  exception when others then if sqlerrm <> 'pro_required' then raise; end if; msg := msg || 'basic-refused '; end;
  insert into public.pro_entitlements (user_id, is_pro, status, current_period_end) values (u, true, 'active', now() - interval '1 day');
  begin perform public.redeem_offer(o1, 'key-xp023-0'); raise exception 'FAIL lapsed allowed';
  exception when others then if sqlerrm <> 'pro_required' then raise; end if; msg := msg || 'lapsed-refused '; end;
  update public.pro_entitlements set current_period_end = now() + interval '30 days' where user_id = u;
  r := public.redeem_offer(o1, 'key-xp023-1');
  select total_xp into t from public.user_xp where user_id = u;
  if t <> 300 or r->>'code' <> 'A1' then raise exception 'FAIL redeem % %', t, r; end if;
  r := public.redeem_offer(o1, 'key-xp023-1');
  if (r->>'replayed')::boolean is not true then raise exception 'FAIL replay'; end if;
  select total_xp into t from public.user_xp where user_id = u;
  if t <> 300 then raise exception 'FAIL replay charged %', t; end if;
  begin perform public.redeem_offer(o2, 'key-xp023-2'); raise exception 'FAIL insufficient allowed';
  exception when others then if sqlerrm <> 'insufficient_xp' then raise; end if; msg := msg || 'insufficient_xp '; end;
  select coalesce(sum(xp),0) into sk from public.user_skill_xp where user_id = u;
  if sk <> 10 then raise exception 'FAIL skills %', sk; end if;
  if not exists (select 1 from public.xp_ledger where user_id = u and event = 'redeem' and points = -200) then raise exception 'FAIL ledger'; end if;
  if not exists (select 1 from public.audit_log where op = 'xp_adjust' and row_key = u::text) then raise exception 'FAIL audit'; end if;
  begin insert into public.xp_ledger (user_id, event, rule_id, source_uid, points) values (u, 'habit_checkin', 'habit_checkin', 't2', -5); raise exception 'FAIL negative award allowed';
  exception when check_violation then msg := msg || 'neg-award-blocked '; end;
  raise exception 'ALL 023 CHECKS PASSED: %', msg;
end $$;
