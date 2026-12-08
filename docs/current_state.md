# Current State — 2026-12-08

## Branches
- Shipping code: `ios/main` = `android/main` = `retire-taskera-id` (1.0.9+55).
- `origin/main` is an **unrelated legacy history** (Nov 26); repointing it to the
  shipping code is approved but pending (force-push needs the owner's hand).
- `hotfix/security-1.0.9` (pushed): ai-proxy Pro gate, fail-closed purchase
  validation + one-purchase-one-account, notification reminder/ID fixes.
- `phase1/foundation` (this branch, on top of the hotfix): FK enforcement, CI,
  migration 010, data-model design, these docs.

## Production (Supabase `dutlcoxtxmnqektttffg`)
- Applied: 001–008, **009** (store_txn_id), **010** (first_seen_at, feedback, link RLS), **011** (XP engine: xp_rules, xp_ledger, user_xp, trigger on sync_items; backfilled 137 rows).
- Deployed: **ai-proxy** with Pro gate (verified: anon → 403).
- **Not yet:** `validate-purchase` deploy (blocked until the
  `GOOGLE_PLAY_SERVICE_ACCOUNT` secret is set); `OPENAI_API_KEY` unset.

## Phase status
- Phase 0 audit: done.
- Phase 1 foundation: code done on `phase1/foundation`; Sentry wired (needs DSN in
  release builds); awaiting main repoint.
- Phase 2 XP engine: server live (011); client `totalXpProvider` + quadratic level curve
  (`lib/data/providers/xp_provider.dart`). No XP UI until Phase 5 dashboard.
- Phase 3 Daily Quests screen: `/focus/quests` + Focus entry strip under Today's progress.
  Quests built on-device (lib/domain/quests), no bonus XP, no server change. Awaiting review.
