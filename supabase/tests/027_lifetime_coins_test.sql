-- 027: spending lowers the balance, never the lifetime total (level).
-- Rolls back. Expected: ERROR "ALL 027 CHECKS PASSED".
do $$
declare u uuid := gen_random_uuid(); m uuid; o uuid; b bigint; l bigint;
begin
  insert into auth.users (id, email, created_at) values (u, u || '@test.invalid', now() - interval '30 days');
  insert into public.pro_entitlements (user_id, is_pro, plan, status, current_period_end)
  values (u, true, 'pro', 'active', now() + interval '30 days'); -- 032: only Pro earns
  -- earn by sync (xp_award path) and by grant (xp_adjust path)
  perform private.xp_award(u, 'goal_complete', 'goal_complete', 'g-027', 1, false);
  perform private.xp_adjust(u, 400, 'test grant', 'T027');
  select total_xp, lifetime_xp into b, l from public.user_xp where user_id = u;
  if b <> 500 or l <> 500 then raise exception 'FAIL earn % %', b, l; end if;
  -- spend
  insert into public.merchants (name) values ('t027') returning id into m;
  insert into public.offers (merchant_id, title, discount_label, rp_cost, valid_to)
  values (m, 'A', 'x', 200, now() + interval '1 day') returning id into o;
  insert into public.voucher_codes (offer_id, code) values (o, 'C1');
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true);
  perform public.redeem_offer(o, 'key-xp027-1');
  select total_xp, lifetime_xp into b, l from public.user_xp where user_id = u;
  if b <> 300 or l <> 500 then raise exception 'FAIL spend % %', b, l; end if;
  -- a correction lowers both
  perform private.xp_adjust(u, -50, 'correction', 'T027b');
  select total_xp, lifetime_xp into b, l from public.user_xp where user_id = u;
  if b <> 250 or l <> 450 then raise exception 'FAIL correction % %', b, l; end if;
  raise exception 'ALL 027 CHECKS PASSED';
end $$;
