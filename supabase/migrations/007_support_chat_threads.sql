-- Turn support_messages into an in-app two-way chat.
--   • thread_key  — one conversation per user: the auth user id for signed-in
--                   users, or 'g:<uuid>' generated on-device for guests.
--   • sender      — 'user' or 'team'. The team replies in-app by signing in
--                   with the support account; users never receive emails.
--   • email       — now optional (only kept for context in the team inbox).
-- All access still goes through the `support-message` edge function.
alter table taskera.support_messages
  add column if not exists thread_key text,
  add column if not exists sender text not null default 'user'
    check (sender in ('user', 'team')),
  add column if not exists seen_by_user boolean not null default false,
  add column if not exists seen_by_team boolean not null default false;

update taskera.support_messages
   set thread_key = coalesce(user_id::text, 'legacy:' || id)
 where thread_key is null;

alter table taskera.support_messages
  alter column thread_key set not null,
  alter column email drop not null;

create index if not exists support_messages_thread_idx
  on taskera.support_messages (thread_key, created_at);
