# Architecture Review — 2026-12-10

Supersedes the Phase 0 audit findings (2026-12-08), which were taken from the stale `macos-app` branch. See also `docs/architecture.md`, `docs/current_state.md` and `docs/todo.md`.
Labels: **[V]** verified · **[I]** inference · **[R]** recommendation · **[U]** unknown.

## Stack [V]

| Layer | Tech | Evidence |
|---|---|---|
| App | Flutter / Dart, package `kaal_app`, app ID `com.port443.kaal` on all platforms | `pubspec.yaml` 1.0.9+57 |
| State | Riverpod 2 | `lib/data/providers/*` |
| Routing | go_router | `lib/routing/app_router.dart` |
| Local DB | Drift | `lib/data/database.dart` |
| Backend | Supabase (Postgres + RLS + edge functions), project `dutlcoxtxmnqektttffg`, schema `public` | `supabase/migrations/001–015`, `supabase/functions/*` |
| CI | GitHub Actions `ci.yml`: `flutter analyze` + `flutter test`. `ios-build.yml` builds TestFlight | `.github/workflows/` |
| Tests | 19 files in `test/`, including `local_xp_test`, `xp_level_test`, `daily_quests_test`, `rewards_screen_test`, `sync_store_test` | `test/` |

## Layers

```
screens/ ─▶ data/providers (Riverpod) ─▶ domain/ (pure Dart: quests, local_xp)
                    │                      
                    ├─▶ Drift (offline-first source of truth for user content)
                    └─▶ Supabase: sync_push → sync_items ─▶ triggers ─▶ xp_ledger / rp_ledger
                                   rpc: redeem_offer, open_affiliate_offer
```

## Server-authoritative pattern [V]

Every table that holds value follows the same three rules:
1. **Clients get SELECT only**, or nothing. No INSERT, UPDATE or DELETE grants: `011:71-72`, `012:61-62`, `014:76-77`, `015:27`.
2. **Writes happen only in triggers or SECURITY DEFINER functions** with `search_path = ''`. Private helpers live in schema `private`, and execute is revoked from public, anon and authenticated (`011:23`, `011:130`, `012:143`).
3. **Idempotency comes from unique constraints**, not application code: `xp_ledger (user_id,event,source_uid)`, `rp_ledger (user_id,idempotency_key)`, `redemptions (user_id,idempotency_key)` and `(user_id,offer_id)`.

The client never decides an XP amount, RP amount, eligibility, redemption validity or voucher availability. **[V]**

## Findings

| # | Finding | Label | Evidence |
|---|---|---|---|
| A1 | XP rules are duplicated in Dart for signed-out users and quest labels. If the rules change server-side, the two drift apart | [V] known, marked `ponytail:` | `lib/domain/progression/local_xp.dart`, `lib/domain/quests/daily_quests.dart:8-9` |
| A2 | `rewards_provider.dart` uses `FutureProvider` (fetch once). The balance uses a stream. After redeeming, the list refreshes by invalidation | [V] | `lib/data/providers/rewards_provider.dart` |
| A3 | Voucher codes are protected only by zero client grants and Supabase disk encryption. There is no column encryption | [V] marked `ponytail:` | `014_rewards_marketplace.sql:13` |
| A4 | RP depends on sync arriving within 2 days. Long-offline users lose streak RP | [V] by design | `012_rp_streak_milestones.sql:8-11` |
| A5 | No audit log table. `rp_ledger` and `redemptions` serve as an implicit audit trail for value movement | [V] | — |
| A6 | `android/main` remote has diverged history and does not have phases 1–11 | [V] | git remotes |
| A7 | No staging Supabase project. Migrations are applied straight to production | [I] | Only one project ID in use |

## Recommendations [R]

- Keep the architecture as it is. Remaining work is additive: one UI section, a few columns and a few controls.
- Before going live, add a staging Supabase branch or project to rehearse migrations 016+.
- If XP rules ever change, have `local_xp.dart` read `xp_rules` (already client-readable) instead of a static copy.
