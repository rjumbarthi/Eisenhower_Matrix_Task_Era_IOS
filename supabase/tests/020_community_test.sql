-- Tests for 020_community.sql (+ 022). Run in the SQL editor after 018–022 are
-- applied. Always ends with an exception, so every write is rolled back.
-- Creates two throwaway users (rolled back with everything else).
-- Expected result: ERROR "ALL 020 CHECKS PASSED".
do $$
declare
  a   uuid := gen_random_uuid();
  b   uuid := gen_random_uuid();
  lid bigint;
  pid uuid;
  ok  boolean;
  n   int;
  nm  text;
begin
  insert into auth.users (id, aud, role, email, created_at, updated_at) values
    (a, 'authenticated', 'authenticated', a || '@test.invalid', now() - interval '30 days', now()),
    (b, 'authenticated', 'authenticated', b || '@test.invalid', now() - interval '30 days', now());

  -- No client write path: authenticated has no table privileges at all.
  if has_table_privilege('authenticated', 'public.community_posts', 'INSERT')
     or has_table_privilege('authenticated', 'public.community_posts', 'SELECT')
     or has_table_privilege('authenticated', 'public.community_profiles', 'UPDATE')
     or has_table_privilege('authenticated', 'public.community_reports', 'SELECT')
     or has_table_privilege('anon', 'public.community_feed', 'SELECT') then
    raise exception 'FAIL client table privileges';
  end if;

  -- Account deletion removes posts, profile, reports and blocks.
  if exists (select 1 from pg_constraint
              where contype = 'f' and confrelid = 'auth.users'::regclass and confdeltype <> 'c'
                and conrelid in ('public.community_posts'::regclass, 'public.community_profiles'::regclass,
                                 'public.community_reports'::regclass, 'public.community_blocks'::regclass)) then
    raise exception 'FAIL account deletion does not cascade';
  end if;

  -- Flag off: sharing refused.
  insert into public.rp_ledger (user_id, delta, reason, rule_id, idempotency_key, details)
  values (a, 10, 'challenge', 'fitness_w3', 'TEST-ch',
          '{"challenge":"fitness","period_start":"2026-12-07","units":3,"tier":10}')
  returning id into lid;
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  update public.app_flags set enabled = false where key = 'community';
  ok := false;
  begin perform public.share_challenge(lid);
  exception when others then ok := sqlerrm = 'community_disabled'; end;
  if not ok then raise exception 'FAIL share while disabled'; end if;

  -- Flag on: A shares their own challenge row; a generated pseudonym appears.
  update public.app_flags set enabled = true where key = 'community';
  pid := public.share_challenge(lid);
  if coalesce((select pseudonym from public.community_profiles where user_id = a), '') !~ '^[A-Z][a-z]+-[0-9]{4}$'
     and not exists (select 1 from public.community_profiles where user_id = a) then
    raise exception 'FAIL default pseudonym';
  end if;

  -- B cannot share A's row.
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  ok := false;
  begin perform public.share_challenge(lid);
  exception when others then ok := sqlerrm = 'not_found'; end;
  if not ok then raise exception 'FAIL shared someone else''s ledger row'; end if;

  -- B sees the post, without A's user id.
  select count(*) into n from public.community_feed where id = pid and not is_mine and rp_earned = 10;
  if n <> 1 then raise exception 'FAIL feed visibility for other user'; end if;
  if exists (select 1 from information_schema.columns
              where table_schema = 'public' and table_name = 'community_feed' and column_name = 'user_id') then
    raise exception 'FAIL feed exposes user_id';
  end if;

  -- Report is stored; B cannot hide A's post.
  perform public.report_post(pid, 'spam');
  if not exists (select 1 from public.community_reports where post_id = pid and reporter = b) then
    raise exception 'FAIL report not stored';
  end if;
  ok := false;
  begin perform public.hide_post(pid);
  exception when others then ok := sqlerrm = 'not_found'; end;
  if not ok then raise exception 'FAIL hid someone else''s post'; end if;

  -- Pseudonym rules.
  ok := false;
  begin perform public.set_pseudonym('Taskera_Team');
  exception when others then ok := sqlerrm = 'pseudonym_not_allowed'; end;
  if not ok then raise exception 'FAIL impersonating pseudonym allowed'; end if;
  -- Innocent names that contain a blocked word are allowed (022).
  foreach nm in array array['Grapefruit', 'Dickens', 'Badminton', 'Staffordshire', 'Therapist', 'Kaala Runner'] loop
    begin perform public.set_pseudonym(nm);
    exception when others then raise exception 'FAIL false positive: % (%)', nm, sqlerrm; end;
  end loop;
  -- …and disguised abusive or impersonating names are still refused.
  foreach nm in array array['TaskeraTeam', 'RealAdmin2', 'admin_team', 'Nazis', 'fuckyou', 'Big-Rape'] loop
    ok := false;
    begin perform public.set_pseudonym(nm);
    exception when others then ok := sqlerrm = 'pseudonym_not_allowed'; end;
    if not ok then raise exception 'FAIL blocked name allowed: %', nm; end if;
  end loop;
  ok := false;
  begin perform public.set_pseudonym('x');
  exception when others then ok := sqlerrm = 'pseudonym_invalid'; end;
  if not ok then raise exception 'FAIL short pseudonym allowed'; end if;
  ok := false;
  begin perform public.set_pseudonym(upper((select pseudonym from public.community_profiles where user_id = a)));
  exception when others then ok := sqlerrm = 'pseudonym_taken'; end;
  if not ok then raise exception 'FAIL duplicate pseudonym (ignoring case) allowed'; end if;

  -- Hide: the author hides it and nobody sees it any more.
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  if not exists (select 1 from public.community_feed where id = pid and is_mine) then
    raise exception 'FAIL author cannot see own post';
  end if;
  perform public.hide_post(pid);
  if exists (select 1 from public.community_feed where id = pid) then
    raise exception 'FAIL hidden post visible to author';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  delete from public.community_blocks where blocker = b;
  if exists (select 1 from public.community_feed where id = pid) then
    raise exception 'FAIL hidden post visible to others';
  end if;

  -- Re-sharing un-hides; blocking then removes it for B.
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  perform public.share_challenge(lid);
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  if not exists (select 1 from public.community_feed where id = pid) then
    raise exception 'FAIL re-share did not un-hide';
  end if;
  perform public.block_author(pid);
  if exists (select 1 from public.community_feed where id = pid) then
    raise exception 'FAIL blocked author still visible';
  end if;

  -- Signed out: the feed is empty.
  perform set_config('request.jwt.claims', '', true);
  if exists (select 1 from public.community_feed) then
    raise exception 'FAIL feed visible when signed out';
  end if;

  -- Deleting A's account removes A's posts and profile, and B's block of A.
  delete from auth.users where id = a;
  if exists (select 1 from public.community_posts where user_id = a)
     or exists (select 1 from public.community_profiles where user_id = a)
     or exists (select 1 from public.community_blocks where blocked = a) then
    raise exception 'FAIL account deletion left community rows';
  end if;

  raise exception 'ALL 020 CHECKS PASSED';
end $$;
