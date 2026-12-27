-- 040: an OAuth (connected app) token reads and pushes sync_items, nothing else.
-- Rolls back. Expected: ERROR "ALL 040 CHECKS PASSED".
do $$
declare u uuid := gen_random_uuid();
  app text := json_build_object('sub', u, 'role', 'authenticated', 'client_id', 'c1')::text;
  me  text := json_build_object('sub', u, 'role', 'authenticated')::text;
  c record;
begin
  insert into auth.users (id, email) values (u, u || '@test.invalid');
  for c in select * from (values
      ('/sync_items','GET',true), ('/rpc/sync_push','POST',true),
      ('/sync_items','DELETE',false), ('/sync_items','PATCH',false),
      ('/profiles','GET',false), ('/rpc/anything','POST',false)) v(path, method, ok) loop
    perform set_config('request.jwt.claims', app, true),
            set_config('request.path', c.path, true), set_config('request.method', c.method, true);
    begin
      perform public.oauth_guard();
      if not c.ok then raise exception 'FAIL allowed % %', c.method, c.path; end if;
    exception when insufficient_privilege then
      if c.ok then raise exception 'FAIL refused % %', c.method, c.path; end if;
    end;
  end loop;
  perform set_config('request.jwt.claims', app, true), set_config('request.path', '/sync_items', true),
          set_config('request.method', 'GET', true),
          set_config('request.headers', '{"accept-profile":"taskera"}', true);
  begin
    perform public.oauth_guard();
    raise exception 'FAIL other schema allowed';
  exception when insufficient_privilege then null;
  end;
  perform set_config('request.headers', '{}', true);
  -- normal app session is untouched
  perform set_config('request.jwt.claims', me, true), set_config('request.path', '/profiles', true);
  perform public.oauth_guard();

  perform set_config('request.jwt.claims', app, true);
  perform public.sync_push('[{"uid":"t040","kind":"notes","data":{"title":"a"},"updated_at":1}]');
  begin
    perform public.sync_push('[{"uid":"t040","kind":"notes","data":{},"updated_at":2,"deleted":true}]');
    raise exception 'FAIL soft delete allowed';
  exception when insufficient_privilege then null;
  end;
  raise exception 'ALL 040 CHECKS PASSED';
end $$;
