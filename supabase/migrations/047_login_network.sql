-- Wi-Fi or mobile data on the login log (046). No released app calls the old
-- signature, so the function is replaced.
-- Rollback: rerun 046's function after
--   drop function public.log_login(text,text,text,boolean,text,text,text);
--   alter table public.login_events drop column network;

alter table public.login_events add column network text;

drop function public.log_login(text,text,text,boolean,text,text);

create function public.log_login(
  p_install_id text, p_model text, p_os text, p_physical boolean,
  p_carrier text, p_app_version text, p_network text)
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
      os_version, is_physical, carrier, app_version, network)
  values (uid, left(coalesce(p_install_id, ''), 64),
    left(coalesce(h ->> 'cf-connecting-ip',
                  trim(split_part(h ->> 'x-forwarded-for', ',', 1)), ''), 45),
    left(h ->> 'cf-ipcountry', 2), left(coalesce(p_model, ''), 100),
    left(p_os, 40), p_physical, left(p_carrier, 60), left(p_app_version, 40), left(p_network, 20))
  on conflict (user_id, install_id, ip, device_model) do update set
    last_seen = now(), os_version = excluded.os_version,
    carrier = excluded.carrier, app_version = excluded.app_version, network = excluded.network;
end $$;

revoke all on function public.log_login(text,text,text,boolean,text,text,text) from public, anon;
grant execute on function public.log_login(text,text,text,boolean,text,text,text) to authenticated;
