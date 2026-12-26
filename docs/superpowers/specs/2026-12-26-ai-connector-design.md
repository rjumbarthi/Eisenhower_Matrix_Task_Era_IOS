# TaskEra AI connector

## Goal
Signed-in users (all plans) use their TaskEra data from Claude, ChatGPT, Cursor and other MCP clients.

## Server
`supabase/functions/mcp`: Streamable HTTP MCP server, built with `@supabase/server`
(`withOAuthProtectedResource` + `withSupabase({ auth: 'user' })`). `verify_jwt = false`;
the function verifies tokens itself.

## Sign-in and consent
- Supabase Auth as OAuth 2.1 server with dynamic client registration.
- Needs asymmetric JWT signing keys.
- Consent page: static web page under `https://apps.port443.llc/kaal/connect`.
  Signs the user in, names the AI app, lists the data it gets, states that data goes to
  that third party, offers Allow and Cancel. Also lists connected apps with Disconnect.

## Tools
`list`, `search`, `get`, `create`, `update`, `complete` over tasks, habits, goals, notes and
calendar events. No delete tool.

- Reads: `sync_items` where `deleted = false`.
- Writes: `sync_push` only, so last-write-wins, coin rules and caps still apply.
- Item data must match what the app applies (`lib/data/sync_store.dart`): the table's column
  names, parents referenced by uid, booleans 0/1, dates in epoch seconds. A new item must
  carry every required column, or the app skips it.
- New uid: 32 hex characters. Natural-key tables (`habit_logs`): `habit_logs:<habit uid>|<log_date>`.
- No plan limits apply to creating these items.
- `search` is the `query` argument of `list`.
- A pre-request hook (migration 040) enforces the security rules below; other edge functions
  refuse connected-app tokens.

Also: subtasks (create, update, complete); read-only habit history and focus sessions; a `context`
tool with quadrant names and time zone, published by the app after consent; items created by AI are
marked (`AI` label on tasks, `✦ Added by AI` on notes, `added_by_ai` in data for all).

## Security
Migration adds restrictive RLS for OAuth tokens (`client_id` claim present):
- no access to any table except `sync_items`, and no write RPC except `sync_push`;
- no `DELETE`, and no setting `deleted = true`.

## App
Settings, "Connect AI": third-party AI disclosure, explicit agree button, server URL to copy,
short steps, link to manage or disconnect. Off until the user connects.

## Store and legal
- Privacy policy names third-party AI connections.
- Review App Store privacy labels and Play Data safety form.

## Testing
- Deno test per tool against local Supabase.
- RLS test in `supabase/tests`: OAuth token cannot delete or reach other tables.
- Round trip: an item created by MCP appears in the app; an app edit is readable by MCP.
- End to end with MCP Inspector, Claude and ChatGPT.

## Later
Claude and ChatGPT directory listings.
