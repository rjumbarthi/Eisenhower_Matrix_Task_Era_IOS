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
- Applied: 001–008, **009** (store_txn_id), **010** (first_seen_at, feedback, link RLS), **011** (XP engine: xp_rules, xp_ledger, user_xp, trigger on sync_items; backfilled 137 rows), **012** (RP streak milestones), **013** (user_skill_xp view), **014** (rewards marketplace, dark), **015** (affiliate clicks).
- `app_flags.rewards = false`: marketplace hidden in app and `redeem_offer` / `open_affiliate_offer` refuse. No merchants or offers exist.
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
  Quests built on-device (lib/domain/quests), no bonus XP, no server change. Approved.
- Phase 4 RP: 7/30/90-day verified streaks → 100/300/750 RP (012). `rpBalanceProvider`.
- Phase 5 progress: Profile "PROGRESS" card — level ring, XP to next level, RP (signed-in only).
- Phase 6 skills: 5 life skills = XP split by rule (013 view); skill rows in the Progress card.
  Achievements stay the existing derived screen (not persisted).
- Phase 7 avatar: level-earned ring on the Profile avatar (5/10/20/30). Unlock-only, no store.
- Phase 8 marketplace: `/profile/rewards`, atomic `redeem_offer` (flag, 7-day account age,
  idempotent, one per offer per user, SKIP LOCKED voucher). Entry: tap Progress card when flag on.
- Phase 9 affiliates: `offers.affiliate_url` + `open_affiliate_offer` (click logged, `subid`).
  No postback receiver until a network is chosen.
- Phase 10 analytics: quest_opened, reward_redeemed, partner_deal_opened. Onboarding and Pro
  unchanged (RP never unlocks Pro or digital content — Guideline 3.1.1).
- Phase 11 QA: 66 unit/widget tests pass; analyze clean; full screenshot harness run.
