-- Tests for 041_invoker_views.sql. Run in the SQL editor after 041. Always ends
-- with an exception, so every write is rolled back.
-- Expected result: ERROR "ALL 041 CHECKS PASSED".
do $$
declare
  a   uuid := gen_random_uuid();
  b   uuid := gen_random_uuid();
  lid bigint;
  pid uuid;
  n   int;
begin
  insert into auth.users (id, aud, role, email, created_at, updated_at) values
    (a, 'authenticated', 'authenticated', a || '@test.invalid', now() - interval '30 days', now()),
    (b, 'authenticated', 'authenticated', b || '@test.invalid', now() - interval '30 days', now());
  insert into public.xp_ledger (user_id, event, rule_id, source_uid, points)
  values (a, 'habit_checkin', 'habit_checkin', 'TEST-041', 5);
  update public.app_flags set enabled = true where key = 'community';
  insert into public.rp_ledger (user_id, delta, reason, rule_id, idempotency_key, details)
  values (a, 10, 'challenge', 'fitness_w3', 'TEST-041',
          '{"challenge":"fitness","period_start":"2026-12-07","units":3,"tier":10}')
  returning id into lid;
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  pid := public.share_challenge(lid);

  -- As the app: A reads own skill XP, B reads none of it but sees A's post.
  set local role authenticated;
  select count(*) into n from public.user_skill_xp where user_id = a;
  if n <> 1 then raise exception 'FAIL own skill XP hidden'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  select count(*) into n from public.user_skill_xp where user_id <> b;
  if n <> 0 then raise exception 'FAIL reads other users'' skill XP'; end if;
  select count(*) into n from public.community_feed where id = pid and not is_mine and rp_earned = 10;
  if n <> 1 then raise exception 'FAIL feed post missing for other user'; end if;
  if has_table_privilege('public.community_posts', 'SELECT') then
    raise exception 'FAIL posts table readable';
  end if;
  reset role;

  if has_table_privilege('anon', 'public.community_feed', 'SELECT')
     or has_function_privilege('anon', 'public.community_feed_rows()', 'EXECUTE') then
    raise exception 'FAIL signed-out access';
  end if;

  raise exception 'ALL 041 CHECKS PASSED';
end $$;
