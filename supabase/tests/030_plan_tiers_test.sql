-- 030: a Basic subscription never passes a Pro check; Pro still does.
-- Rolls back. Expected: ERROR "ALL 030 CHECKS PASSED".
do $$
declare b uuid := gen_random_uuid(); p uuid := gen_random_uuid();
begin
  insert into auth.users (id, email) values (b, b || '@test.invalid'), (p, p || '@test.invalid');
  insert into public.pro_entitlements (user_id, is_pro, plan, status, current_period_end)
  values (b, true, 'basic', 'active', now() + interval '30 days'),
         (p, true, 'pro',   'active', now() + interval '30 days');
  if private.has_pro(b) then raise exception 'FAIL basic passed has_pro'; end if;
  if not private.has_pro(p) then raise exception 'FAIL pro refused'; end if;
  begin
    update public.pro_entitlements set plan = 'gold' where user_id = b;
    raise exception 'FAIL unknown plan accepted';
  exception when check_violation then null;
  end;
  raise exception 'ALL 030 CHECKS PASSED';
end $$;
