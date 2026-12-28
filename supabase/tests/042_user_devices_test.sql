-- Tests for 042_user_devices.sql. Run in the SQL editor after 042. Always ends
-- with an exception, so every write is rolled back.
-- Expected result: ERROR "ALL 042 CHECKS PASSED".
do $$
declare
  a  uuid := gen_random_uuid();
  b  uuid := gen_random_uuid();
  n  int;
  ok boolean;
begin
  insert into auth.users (id, aud, role, email, created_at, updated_at) values
    (a, 'authenticated', 'authenticated', a || '@test.invalid', now(), now()),
    (b, 'authenticated', 'authenticated', b || '@test.invalid', now(), now());

  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  set local role authenticated;
  -- The app's upsert: same platform updates, another platform adds a row.
  insert into public.user_devices (user_id, platform, app_version) values (a, 'ios', '1')
    on conflict (user_id, platform) do update set app_version = excluded.app_version;
  insert into public.user_devices (user_id, platform, app_version) values (a, 'ios', '2')
    on conflict (user_id, platform) do update set app_version = excluded.app_version;
  insert into public.user_devices (platform) values ('android');
  select count(*) into n from public.user_devices;
  if n <> 2 then raise exception 'FAIL own rows: %', n; end if;

  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  select count(*) into n from public.user_devices;
  if n <> 0 then raise exception 'FAIL reads another user''s devices'; end if;
  ok := false;
  begin insert into public.user_devices (user_id, platform) values (a, 'web');
  exception when others then ok := true; end;
  if not ok then raise exception 'FAIL wrote another user''s device'; end if;
  reset role;

  if has_table_privilege('anon', 'public.user_devices', 'SELECT') then
    raise exception 'FAIL signed-out access';
  end if;
  delete from auth.users where id = a;
  if exists (select 1 from public.user_devices where user_id = a) then
    raise exception 'FAIL account deletion left devices';
  end if;

  raise exception 'ALL 042 CHECKS PASSED';
end $$;
