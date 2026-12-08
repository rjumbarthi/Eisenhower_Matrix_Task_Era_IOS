# Architecture

App identity: **`com.port443.kaal`** on every platform (never `com.port443.taskera`).
Backend: Supabase project `TaskEra` (`dutlcoxtxmnqektttffg`), schema `public`.

## Client (Flutter / Dart)
- **UI** `lib/screens/**`, shared widgets `lib/widgets/**`, tokens `lib/theme/**`.
- **State** Riverpod 2 (hand-written providers, `lib/data/providers/**`).
- **Routing** go_router (`lib/routing/app_router.dart`, `routes.dart`).
- **Local DB** Drift/SQLite (`lib/data/database.dart`, tables in `lib/data/tables/`).
  `beforeOpen` installs sync triggers (`SyncStore.install`) then
  `enforceForeignKeys()` (orphan cleanup + `PRAGMA foreign_keys = ON`).
- **Sync** `lib/data/sync_store.dart` + `lib/services/sync_service.dart`.
  SQLite triggers mark every insert/update/delete dirty in `sync_meta`; push via
  RPC `sync_push(items)`, pull by `seq` cursor + realtime. Items are keyed by
  `(user_id, uid)`; local integer ids never leave the device; natural keys for
  habit logs and links; deletes are tombstones; newest `updated_at` wins.
- **Entitlements** `lib/data/providers/ai_access_provider.dart`: Pro =
  server row `pro_entitlements` (streamed), cached in prefs for offline.

## Server (Supabase)
| Object | Purpose |
|---|---|
| `sync_items` + `sync_push()` (008) | all user data; `first_seen_at` (010) = server receive time |
| `pro_entitlements` (004/005/009) | server-written Pro state; `store_txn_id` binds a purchase to one account |
| `support_messages` (006/007) | support chat |
| `feedback` (010) | insert-only bug/feature reports |
| legacy per-table tables (001–003) | used only by pre-sync builds |
| fn `validate-purchase` | App Store / Play verification → `pro_entitlements`; fails closed without secrets |
| fn `ai-proxy` | Claude/OpenAI; managed keys require active Pro; own-key passthrough |
| fn `razorpay-webhook`, `delete-account`, `support-message` | as named |

## Rules
- Anything with value (Pro, XP, Reward Points) is decided server-side; clients
  get read-only grants on those tables.
- Ledgers are append-only with unique idempotency keys (see
  `docs/progression_rewards_data_model.md`).
- XP never converts to RP.
