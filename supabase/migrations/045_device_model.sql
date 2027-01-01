-- Device model, OS version and emulator flag (042), to spot fraud and abuse.
-- Client-reported, so a signal only, never proof. IPs are in auth.sessions.
-- Rollback: alter table public.user_devices
--   drop column device_model, drop column os_version, drop column is_physical;

alter table public.user_devices
  add column device_model text check (length(device_model) <= 100),
  add column os_version   text check (length(os_version) <= 40),
  add column is_physical  boolean;
