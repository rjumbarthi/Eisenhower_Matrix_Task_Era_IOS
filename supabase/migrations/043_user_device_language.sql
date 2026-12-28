-- The device's language (e.g. 'pt-BR'), recorded with the platform (042).
-- Rollback: alter table public.user_devices drop column language;

alter table public.user_devices add column language text check (length(language) <= 35);
