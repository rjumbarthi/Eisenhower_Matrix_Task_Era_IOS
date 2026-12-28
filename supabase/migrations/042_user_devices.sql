-- Which platforms each account uses (analytics, future features). One row per
-- user and platform, so a phone and a desktop do not overwrite each other.
-- No device identifiers. The app writes it only while "Share usage analytics"
-- is on; account deletion removes it.
-- Rollback: drop table public.user_devices;

create table public.user_devices (
  user_id     uuid        not null default auth.uid() references auth.users(id) on delete cascade,
  platform    text        not null check (platform in ('android', 'ios', 'macos', 'windows', 'linux', 'web')),
  app_version text        check (length(app_version) <= 40),
  first_seen  timestamptz not null default now(),
  last_seen   timestamptz not null default now(),
  primary key (user_id, platform)
);

alter table public.user_devices enable row level security;
create policy "own devices" on public.user_devices for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy no_oauth_clients on public.user_devices as restrictive for all to authenticated
  using ((select auth.jwt() ->> 'client_id') is null);
revoke all on public.user_devices from anon, authenticated;
grant select, insert, update on public.user_devices to authenticated;
