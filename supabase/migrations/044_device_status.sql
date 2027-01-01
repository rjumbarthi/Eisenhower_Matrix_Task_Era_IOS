-- What the phone reported at the last app open (042): notifications allowed and
-- the placed home/lock screen widgets. A phone can't report its own uninstall,
-- so likely_uninstalled lists devices not opened for 14 days.
-- Rollback: drop view public.likely_uninstalled;
--   alter table public.user_devices drop column notifications_on, drop column widgets;

alter table public.user_devices
  add column notifications_on boolean,
  add column widgets text[] check (cardinality(widgets) <= 50);

create view public.likely_uninstalled with (security_invoker = true) as
  select user_id, platform, app_version, last_seen
  from public.user_devices
  where last_seen < now() - interval '14 days';
revoke all on public.likely_uninstalled from anon, authenticated;
