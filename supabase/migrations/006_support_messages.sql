-- Settings → "Message the team": one-way support messages from users.
-- Written only by the `support-message` edge function (service role), which
-- also emails the team via Resend with reply_to = the user's email. The team
-- answers from their inbox; there is no in-app reply channel.
create table if not exists taskera.support_messages (
  id          bigint generated always as identity primary key,
  user_id     uuid references auth.users(id) on delete cascade,  -- null for local-only (guest) users
  email       text not null,
  message     text not null check (char_length(message) between 1 and 4000),
  platform    text,
  app_version text,
  emailed     boolean not null default false,
  created_at  timestamptz not null default now()
);

create index if not exists support_messages_email_created_idx
  on taskera.support_messages (email, created_at desc);

-- RLS on with no client policies: clients can't read or write directly;
-- only the edge function's service role touches this table.
alter table taskera.support_messages enable row level security;
