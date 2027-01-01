-- One row per account, install, IP and model, for fraud and abuse checks.
-- IP and country come from the request headers, not from the app; the rest is
-- client-reported. Users cannot read it; account deletion removes it.
-- Rollback: drop function public.log_login(text,text,text,boolean,text,text);
--   drop table public.login_events;

create table public.login_events (
  id           bigint generated always as identity primary key,
  user_id      uuid not null references auth.users(id) on delete cascade,
  install_id   text not null,
  ip           text not null,
  country      text,
  device_model text not null,
  os_version   text,
  is_physical  boolean,
  carrier      text,
  app_version  text,
  first_seen   timestamptz not null default now(),
  last_seen    timestamptz not null default now(),
  unique (user_id, install_id, ip, device_model)
);

alter table public.login_events enable row level security;
revoke all on public.login_events from anon, authenticated;

create function public.log_login(
  p_install_id text, p_model text, p_os text, p_physical boolean,
  p_carrier text, p_app_version text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  h json := nullif(current_setting('request.headers', true), '')::json;
begin
  if uid is null or (auth.jwt() ->> 'client_id') is not null then return; end if;
  delete from public.login_events
    where user_id = uid and last_seen < now() - interval '12 months';
  -- A hostile client can send random install ids; this bounds what it can add.
  if (select count(*) from public.login_events where user_id = uid) >= 500 then return; end if;
  insert into public.login_events (user_id, install_id, ip, country, device_model,
      os_version, is_physical, carrier, app_version)
  values (uid, left(coalesce(p_install_id, ''), 64),
    left(coalesce(h ->> 'cf-connecting-ip',
                  trim(split_part(h ->> 'x-forwarded-for', ',', 1)), ''), 45),
    left(h ->> 'cf-ipcountry', 2), left(coalesce(p_model, ''), 100),
    left(p_os, 40), p_physical, left(p_carrier, 60), left(p_app_version, 40))
  on conflict (user_id, install_id, ip, device_model) do update set
    last_seen = now(), os_version = excluded.os_version,
    carrier = excluded.carrier, app_version = excluded.app_version;
end $$;

revoke all on function public.log_login(text,text,text,boolean,text,text) from public, anon;
grant execute on function public.log_login(text,text,text,boolean,text,text) to authenticated;
