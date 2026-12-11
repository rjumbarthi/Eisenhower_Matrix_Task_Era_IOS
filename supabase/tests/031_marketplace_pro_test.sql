-- 031: partner links are Pro-only and hidden from direct reads; previews stay.
-- Rolls back. Expected: ERROR "ALL 031 CHECKS PASSED".
do $$
declare b uuid := gen_random_uuid(); p uuid := gen_random_uuid(); m uuid; o uuid; url text; n int;
begin
  insert into auth.users (id, email) values (b, b || '@test.invalid'), (p, p || '@test.invalid');
  insert into public.pro_entitlements (user_id, is_pro, plan, status)
  values (b, true, 'basic', 'active'), (p, true, 'pro', 'active');
  insert into public.merchants (name) values ('TEST merchant 031') returning id into m;
  insert into public.offers (merchant_id, title, discount_label, rp_cost, valid_from, valid_to, active,
                             offer_type, affiliate_url, disclosure)
  values (m, 'TEST deal 031', '10%', 1, now() - interval '1 day', now() + interval '1 day', true,
          'affiliate', 'https://example.test/deal', 'TEST affiliate link')
  returning id into o;

  -- Basic: sees the offer (locked preview), cannot read or open the link.
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from public.offers where id = o and is_affiliate;
  if n <> 1 then raise exception 'FAIL basic cannot preview offer'; end if;
  begin
    perform affiliate_url from public.offers where id = o;
    raise exception 'FAIL affiliate_url readable';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.open_affiliate_offer(o);
    raise exception 'FAIL basic opened deal';
  exception when raise_exception then
    if sqlerrm <> 'pro_required' then raise; end if;
  end;

  -- Pro: gets the tagged link.
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  url := public.open_affiliate_offer(o);
  if url not like 'https://example.test/deal?subid=%' then raise exception 'FAIL pro url %', url; end if;
  reset role;
  raise exception 'ALL 031 CHECKS PASSED';
end $$;
