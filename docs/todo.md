# TODO

## Owner actions
- [ ] Repoint `origin/main` to shipping code (tag old main `legacy-main-2026-11-26`).
- [ ] Set `GOOGLE_PLAY_SERVICE_ACCOUNT` secret, then deploy `validate-purchase`.
- [x] Crash reporting: Sentry (decided 2026-12-08).
- [ ] Create Sentry project; add `--dart-define=SENTRY_DSN=...` to ios-build / macos / Android release builds.
- [ ] Privacy policy + App Store privacy labels + Play Data Safety: declare crash diagnostics (pseudonymous user id, no PII; honors the analytics opt-out).
- [ ] Decide RP verification bar, launch regions, admin back-office (data model §5).
- [ ] Review 2 `pro_entitlements` rows with `is_pro=true, status=expired` (manual grants?).

## Phase 1 (foundation) — remaining
- [x] Migration 010 applied to production + verified (anon insert into feedback, rolled back).
- [x] Crash reporting wired into `main.dart` (Sentry, DSN via dart-define).
- [ ] Merge hotfix + phase1 into main via PR once main is repointed.

## Known issues carried forward (audit)
- Pomodoro sessions not logged to `focus_sessions` on every path.
- No recurrence engine (`recurrenceLabel` is text only).
- Razorpay UPI path cannot grant Pro (static link, no user id).
- iPad/foldable layouts; accessibility (no Semantics, forced text scale).
- External calendar fetch never called.
