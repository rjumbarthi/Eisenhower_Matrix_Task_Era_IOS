# TODO

## Owner actions
- [ ] Repoint `origin/main` to shipping code (tag old main `legacy-main-2026-11-26`).
- [ ] Set `GOOGLE_PLAY_SERVICE_ACCOUNT` secret, then deploy `validate-purchase`.
- [x] Crash reporting: Sentry (decided 2026-12-08).
- [ ] Create Sentry project; add `--dart-define=SENTRY_DSN=...` to ios-build / macos / Android release builds.
- [ ] Privacy policy + App Store privacy labels + Play Data Safety: declare crash diagnostics (pseudonymous user id, no PII; honors the analytics opt-out).
- [ ] Decide RP verification bar, launch regions, admin back-office (data model §5).
- [ ] Marketplace go-live: signed merchant + voucher codes loaded (SQL/dashboard), legal
      terms for RP (non-cash, no transfer), then `update app_flags set enabled=true where key='rewards'`.
- [ ] Affiliate: pick a network; then build the postback receiver (match `subid` → offer_clicks).
- [ ] Review 2 `pro_entitlements` rows with `is_pro=true, status=expired` (manual grants?).

## Phase 1 (foundation) — remaining
- [x] Migration 010 applied to production + verified (anon insert into feedback, rolled back).
- [x] Crash reporting wired into `main.dart` (Sentry, DSN via dart-define).
- [ ] Merge hotfix + phase1 into main via PR once main is repointed.

## Follow-ups from Phases 3–11
- [ ] Verify Daily Quests split pane + Progress card on a real iPad / foldable.
- [ ] Brain Dump + Focus List still have private `_SubHeader` copies (use `KaalSubHeader`).
- [ ] Voucher codes rely on disk encryption + zero grants; add Vault column encryption if codes gain cash-like value.
- [ ] Local Windows SDK 10.0.28000 is broken (mt.exe missing MidlrtMd.dll); repair to build Windows.

## Known issues carried forward (audit)
- Pomodoro sessions not logged to `focus_sessions` on every path.
- No recurrence engine (`recurrenceLabel` is text only).
- Razorpay UPI path cannot grant Pro (static link, no user id).
- iPad/foldable layouts; accessibility (no Semantics, forced text scale).
- External calendar fetch never called.
