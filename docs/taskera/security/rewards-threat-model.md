# Rewards Threat Model — 2026-12-10

Scope: XP, RP, redemption, affiliate clicks. Assets: RP balances, voucher codes, merchant trust, user privacy.
Labels: **[V]** verified · **[I]** inference · **[R]** recommendation · **[U]** unknown.
Timing key for gaps: **Before flag-on** = needed before `app_flags.rewards = true`. **Scale** = needed before broad marketing.

| # | Threat (STRIDE) | Existing control | Gap / action |
|---|---|---|---|
| T1 | **Tampering:** client sends an inflated XP or RP amount | No client write grants on any ledger. Amounts come from `xp_rules` / `rp_rules` inside triggers (`011:71`, `012:61`) **[V]** | None |
| T2 | **Tampering:** back-filling check-ins to fake a streak | `first_seen_at` server-clock window on every day (`012:7-11`) **[V]** | None |
| T3 | **Tampering:** many trivial habits to multiply RP | One award per rule per window across all habits (`012:12-14`) **[V]** | None |
| T4 | **Spoofing:** multi-account farming | Account must be ≥ 7 days old to redeem; one redemption per offer per user (`014`) **[V]** | **Scale:** device attestation (App Attest / Play Integrity) at redeem; per-device redemption cap. **[R]** |
| T5 | **Tampering:** self-reported check-ins (the user taps "done" without doing the habit) | None possible for free-form habits **[V]** | Accept for the MVP. RP is capped and needs streaks. For sponsored fitness offers, require HealthKit / Health Connect (v2) **[R]** |
| T6 | **Repudiation / replay:** double redemption on retry | `unique(user_id, idempotency_key)` + replay branch (`014`) **[V]** | None |
| T7 | **Race:** two parallel redeems overspend the balance | `user_rp … for update` (`014`) **[V]** | None |
| T8 | **Race:** two users receive the same code | `for update skip locked` + `status='issued'` (`014`) **[V]** | None |
| T9 | **Info disclosure:** client reads the voucher pool | No grant on `voucher_codes` (`014:76-77`) **[V]** | None |
| T10 | **Info disclosure:** user reads another user's codes | RLS on `redemptions` limited to own rows **[V]** (`014:66-77`) | None |
| T11 | **Info disclosure:** codes at rest | Disk encryption only; marked `ponytail:` (`014:13`) **[V]** | **Before flag-on, if any offer has meaningful value (threshold = owner decision D6):** Supabase Vault column encryption **[R]** |
| T12 | **Elevation:** insider / admin loads fake offers or grants RP | Only the owner has dashboard access **[I]** | **Before flag-on:** `audit_log` trigger on `offers`, `voucher_codes`, `rp_ledger` manual inserts; 2FA on the Supabase account **[R]** |
| T13 | **DoS / abuse:** RPC spam (`redeem_offer`, `open_affiliate_offer`) | Row locks bound the cost; no rate limit **[V]** | **Before flag-on:** per-user rate limit on `open_affiliate_offer` (e.g. 30 per hour, counted in `offer_clicks`) **[R]** |
| T14 | **Info disclosure:** user data sent to merchants | Nothing leaves the schema; affiliate gets an opaque `subid` only (`015:1-5`) **[V]** | Keep. Record consent in the terms acknowledgement **[R]** |
| T15 | **Spoofing:** forged affiliate postbacks | No receiver exists **[V]** | When built, verify the network's HMAC/IP and dedupe on `subid` **[R]** |
| T16 | **Tampering:** RP awarded while the account is mid-deletion | Ledgers cascade on `auth.users` delete **[V]** | None |
| T17 | **Abuse:** sold-out pool or expired codes delivered | Sold-out handled. Expiry not modelled **[V]** | Add `voucher_codes.expires_at` and skip expired codes (rewards-system-design §6) **[R]** |

## Privacy rules [R]

- Merchants receive nothing. Affiliate networks receive a click UUID only.
- PostHog events stay keyed on the user UUID. No task, goal or note content is sent in reward events (`quest_opened` sends only `kind` and `done` **[V]**).
- Delete-account removes all RP and redemption rows through cascade **[V]**.

## Before-flag-on checklist

1. T12 audit log + Supabase 2FA.
2. T13 click rate limit.
3. T11 decision on code encryption, based on offer value.
4. T17 voucher expiry.
5. Legal RP terms published, with an acknowledgement in the redeem sheet.
6. Manual concurrency test: N parallel `redeem_offer` calls lead to exactly 1 success per user and offer.
7. Remove the TestFlight test goods (`supabase/seed/test_goods.sql`, removal script at the top).
8. Review XP daily caps now that XP buys goods (023).

---

## Revision B threats (2026-12-10): challenges, products, community

| # | Threat | Control (proposed) |
|---|---|---|
| T18 | Repeated check-ins to inflate a challenge | One unit per challenge per local day. `first_seen_at` window as in 012. The Drift unique key `(habitId, logDate)` already blocks duplicates client-side **[V]** |
| T19 | Fake sessions (tap without exercising) | Cannot be prevented for self-reported data. Bound it with weekly tier caps (max 20 + 10 RP/week), no reward for longer/harder sessions, no verified badge **[R]** |
| T20 | Task splitting / create-and-tick | Server-derived "meaningful": Q2 or P1/P2, ≥1 h between create and done, ≤2 per day count **[R]** |
| T21 | Changing a habit's category after the fact | The category is read from the habit's server row at check-in time and stored in ledger `details`. Category changes apply only to future days **[R]** |
| T22 | Device clock / timezone manipulation | Day boundaries use the server `first_seen_at` window. A change of timezone offset by more than 14 h in a week is flagged **[R]** |
| T23 | Referral abuse | Referrals earn **no RP** in the MVP **[R]** (`referral_screen.dart` exists, with no backend) |
| T24 | Voucher sharing | One code per user per offer **[V]**. Single-use enforcement is the merchant's. Terms forbid sharing **[R]** |
| T25 | Inventory oversell on funded claims | `inventory_total` decremented inside `redeem_offer` under the offer row lock **[R]** |
| T26 | Fabricated community posts or testimonials | Posts are server-generated from real rows only. No client INSERT. No free text **[R]** |
| T27 | Community privacy leak | The feed view exposes pseudonym + category-level fields only. Opt-in per post. Hide = immediate. Cascade on account delete **[R]** |
| T28 | Abusive pseudonyms | Word filter + report + block (App Store 1.2) **[R]** |
| T29 | Fake scarcity / popularity | "N left" only from real `inventory_total`. No view counters. "Popular" only from real redemption counts **[R]** |
| T30 | Health data over-collection | No HealthKit / Health Connect in the MVP. If added later: read-only workout existence, evaluated on the device, only a boolean sent to the server **[R]** |
| T31 | Admin RP grants without trace | `rp_adjust` is service-role only and writes `audit_log`; every correction is a visible ledger row **[R]** |

## Status — 2026-12-11

T12, T13, T22 and T31 controls are written in `supabase/migrations/019_security_controls.sql` with tests in `supabase/tests/019_security_controls_test.sql`. **Applied 2026-12-11** with fix `021_audit_cascade_fix.sql`; tests passed. Supabase 2FA (T12) is an account setting for the owner, not code.
T26–T28 (community) are written in `supabase/migrations/020_community.sql` with tests in `supabase/tests/020_community_test.sql`. **Applied 2026-12-11**; tests passed; `community` flag off. The pseudonym word list is a short seed in `private.blocked_words`; extend it before the flag goes on. Since `022_pseudonym_word_match.sql` each word is matched as a `substring` (slurs, brand) or a whole `word` (ambiguous terms such as admin, dick, rape), so names like Grapefruit, Dickens and Badminton are allowed. To add a word: `insert into private.blocked_words (word, match) values ('…', 'word');`.

**023 XP store (applied 2026-12-11).** The store now spends XP, so XP is a currency: anything that farms XP (task toggling, back-dated focus sessions, goal flips) now converts to goods. Existing controls: unique `(user, event, source_uid)` ledger key, per-event daily caps, 7-day account age, one claim per offer per user, row-locked balance, idempotent replay. Gaps: XP daily caps were tuned for levels, not money-like value, so review them before real merchants; `tz_jump` and other risk flags are not checked by `redeem_offer`. `private.xp_adjust` is SQL-editor only and audited (`audit_log` op `xp_adjust`). Negative ledger rows are allowed only for events `redeem` and `adjust`.

**Test goods (2026-12-11).** `supabase/seed/test_goods.sql` put five clearly-labelled TEST items with dummy codes in production for TestFlight. They are visible to all signed-in users. Removal is item 7 of the before-flag-on checklist.

**025 RP retired (applied 2026-12-11).** Owner decision: one currency. Challenge payouts still run through `rp_rules` / `rp_ledger` (needed to pay only tier differences), but trigger `rp_mirror_xp` copies every positive row into `xp_ledger` as event `bonus` (`source_uid 'rp:<id>'`, so no double pay). Existing balances (1 user, 5 RP) moved to XP with an audited `converted` row. Bonus XP is left out of skill bars. Test: `supabase/tests/025_rp_retired_into_xp_test.sql`.

**Community on (2026-12-11).** `app_flags.community = true` by owner request. `026_blocked_words_extend.sql` added 31 English slurs, sexual terms and impersonation words (`helpdesk`, `verified`, `sysadmin`, `mod`). Checked: Hancock, Analyst, Cucumber, Sussex, "Modern Mike" allowed; BigCock, "Mod Team", "Verified Coach" refused. Known false positive (pre-existing): Scunthorpe (`cunt` is substring). **Open:** no lists for the other 10 app languages; needs a native speaker per language.

## XP cap review (2026-12-11)

XP now buys goods, so the earning rules are the price of the store. All XP comes from client-synced rows; the server cannot prove the work happened. [V] from `011_xp_engine.sql` and live `xp_rules`:

| Source | XP | Daily cap (UTC day) | Gate |
|---|---|---|---|
| Habit check-in | 4–10 by category | 150 | none (RP challenges use the 2-day sync window; XP does not) |
| Task done | 2–15 by quadrant | 200 | none (challenges need ≥1 h between create and done; XP does not) |
| Focus minute | 1/min, ≤60 per session | 240 | session row says `completed` |
| Goal completed | 100 | **none** | goal row says `progress_pct >= 1` |
| Challenge bonus (025) | ≤20 + ≤10 a week, 40 per 30 days | rule tiers | server window checks |

Findings:

1. **[V] Goal XP is unlimited.** Creating a goal at 100 % and syncing pays 100 XP, again and again. The cheapest TEST item is 50 XP. **Fix [R]:** `update public.xp_rules set daily_cap = 100 where rule_id = 'goal_complete';` (one goal a day). Not applied: earning rules are an owner decision.
2. **[I] Capped sources allow up to 590 XP a day** (≈ 4,100 a week) for anyone scripting syncs. Price real goods against that ceiling, not typical use: the owner sets the XP value of goods so that a month of maximum farming costs less than one Pro month earns.
3. **[R] Optional hardening, cheap:** reuse the challenge gates for XP — task XP only when done ≥1 h after creation, habit XP only within the 2-day sync window. Both are one condition in `private.xp_evaluate`.
4. Existing limits that still hold: Pro only (024), account ≥7 days, one claim per offer per account, row-locked balance.


## 028 gaps G5/G6 closed (2026-12-11)

- G5: habit check-ins outside [log day − 1 h, + 2 days] of server first-seen time pay 0 Coins.
- G6: goals pay only when first seen ≥ 24 h earlier; `goal_complete` daily_cap is now 100 (one goal a day). The 590 Coins/day farm ceiling from the cap review drops to about 530.

## Plans and an unverified-purchase hole closed (2026-12-12)

- Found: the LIVE `validate-purchase` (v11) predated the repo. With `GOOGLE_PLAY_SERVICE_ACCOUNT` unset it granted Pro to any signed-in caller that posted `platform: android` with any token — unverified. No Play rows existed (all 3 entitlements are App Store), so it was never used.
- Fixed by deploying the repo version: missing store secrets now return 503 and touch nothing; one purchase holds Pro on one account (transfer); debug text no longer stored.
- Consequence: Android purchases cannot grant anything until the owner adds the `GOOGLE_PLAY_SERVICE_ACCOUNT` secret (Play Console service account with androidpublisher access).
- Basic (030): the plan comes from the store-verified product id, never the client's claim; Apple matches by any product when the client sends none, so the verified `productId` is what counts.
