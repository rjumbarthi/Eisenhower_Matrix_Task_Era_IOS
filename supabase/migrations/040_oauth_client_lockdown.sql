-- 040: confine OAuth (connected AI app) tokens. They carry a client_id claim.
-- Allowed: read sync_items, write through sync_push, never delete.
-- App sessions have no client_id and are unaffected.
-- Rollback:
--   alter role authenticator reset pgrst.db_pre_request; notify pgrst, 'reload config';
--   drop trigger oauth_no_delete on public.sync_items;
--   drop function private.oauth_no_delete(), public.oauth_guard();
--   and drop every policy named no_oauth_clients.
begin;

create function public.oauth_guard() returns void
language plpgsql set search_path = '' as $$
declare
  claims jsonb := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
  path text := current_setting('request.path', true);
  method text := current_setting('request.method', true);
  headers jsonb := nullif(current_setting('request.headers', true), '')::jsonb;
  -- The taskera schema is exposed too and could hold same-named tables.
  profile text := coalesce(headers->>'accept-profile', headers->>'content-profile', 'public');
begin
  if claims->>'client_id' is null then return; end if;
  if profile <> 'public' then
    raise insufficient_privilege using message = 'not allowed for connected apps';
  end if;
  if path = '/sync_items' and method in ('GET', 'HEAD') then return; end if;
  if path = '/rpc/sync_push' and method = 'POST' then return; end if;
  raise insufficient_privilege using message = 'not allowed for connected apps';
end $$;
grant execute on function public.oauth_guard() to anon, authenticated, service_role;

create function private.oauth_no_delete() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.deleted and (select auth.jwt()->>'client_id') is not null then
    raise insufficient_privilege using message = 'connected apps cannot delete';
  end if;
  return new;
end $$;
create trigger oauth_no_delete before insert or update on public.sync_items
  for each row execute function private.oauth_no_delete();

-- Realtime and Storage do not pass through the pre-request hook.
do $$
declare t record;
begin
  for t in select schemaname, tablename from pg_tables
           where (schemaname = 'public' and tablename <> 'sync_items')
              or schemaname = 'taskera'
              or (schemaname = 'storage' and tablename = 'objects') loop
    execute format(
      'create policy no_oauth_clients on %I.%I as restrictive for all to authenticated '
      'using ((select auth.jwt()->>''client_id'') is null) '
      'with check ((select auth.jwt()->>''client_id'') is null)', t.schemaname, t.tablename);
  end loop;
end $$;

alter role authenticator set pgrst.db_pre_request = 'public.oauth_guard';
notify pgrst, 'reload config';
commit;
