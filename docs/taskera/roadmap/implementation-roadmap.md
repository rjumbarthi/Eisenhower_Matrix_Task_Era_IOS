# Implementation Roadmap — 2026-12-10

The 15 steps from the brief, mapped to the verified state of `phase1/foundation` @ `1289cba`.
Labels: **[V]** verified · **[R]** recommendation · **[U]** unknown.

## Status of the brief's 15 steps

| # | Step | Status | Evidence |
|---|---|---|---|
| 1 | Repository & architecture audit | Done | `architecture/architecture-review.md` |
| 2 | Scope & screen inventory approval | **Awaiting approval** | `product/*` |
| 3 | Data model & backend | Done | migrations 008, 010–015 **[V]** |
| 4 | XP engine | Done | `011`, `local_xp.dart` **[V]** |
| 5 | Daily Quest engine | Done (daily); weekly/monthly not started | `daily_quests.dart` **[V]** |
| 6 | Milestone verification & RP | Done | `012` **[V]** |
| 7 | Life Progress | Done | `progress_screen.dart` **[V]** |
| 8 | Skill Tree & Achievements | Partly done: skills list + derived achievements | `skill_row.dart`, `achievements_screen.dart` **[V]** |
| 9 | Reward Wallet | Balance only. **RP history missing** | `rewards_screen.dart` **[V]** |
| 10 | Store & Details | Done (dark) | `rewards_screen.dart`, `014` **[V]** |
| 11 | Redemption & Active Rewards | Done (dark). **Expiry and instructions missing** | `014`, "YOUR CODES" **[V]** |
| 12 | Avatar | Level frames done | `avatarFrameForLevel` **[V]** |
| 13 | Affiliate & merchant | Clicks done. **Postback receiver and merchants missing** | `015` **[V]** |
| 14 | Onboarding, analytics, monetization | Existing onboarding and paywall; quest analytics event | `onboarding/*`, `AnalyticsService` **[V]** |
| 15 | Security, responsive, release | Ongoing; TestFlight +57 shipped | CI `ci.yml` **[V]** |

## Remaining work, in order [R]

Each step needs Rajesh's approval before it starts.

| Order | Work | Depends on | Test gate | Size |
|---|---|---|---|---|
| R1 | **RP HISTORY section** on the Rewards screen (reads `rp_ledger`), plus "N RP more needed" hint | none | Widget test in `rewards_screen_test.dart`; screenshot check | S |
| R2 | Migration 016: offer `category`, `terms`, `instructions`, `regions`; voucher `expires_at`; `redeem_offer` skips expired codes. Show terms and expiry in the sheet and in YOUR CODES | R1, staging DB **[U]** | SQL tests: expired code never issued; replay unchanged | M |
| R3 | Threat-model controls before flag-on (T11–T13, T17): audit log, click rate limit, encryption decision | R2 | Parallel-redeem test; rate-limit test | M |
| R4 | Legal: RP terms, regions, consent acknowledgement in the redeem sheet | Legal counsel **[U]** | Legal sign-off | Business |
| R5 | Merchant onboarding: ≥1 signed merchant, real codes loaded through the dashboard | R4 | Redeem a real code end-to-end on TestFlight | Business |
| R6 | **Flag on** (`app_flags.rewards = true`) for internal testers, then for everyone | R1–R5 | 1 week internal; monitor `rp_ledger` and `redemptions` | S |
| R7 | Affiliate network + postback receiver edge function | Network choice **[U]** | Signature + dedupe tests | M |
| R8 (v1.1) | Weekly / monthly challenges; persisted achievements with dates; Skill Tree screen | R6 | Unit tests in `domain/` | L |
| R9 (scale) | Device attestation at redeem; per-device caps | R6 | Attestation failure → refusal | M |
| R10 | iPad / foldable layout verification; `android/main` reconciliation | Owner decision | Screenshots on iPad and foldable | M |

The critical path to a live marketplace is **R1 → R2 → R3 → R4 → R5 → R6**. R4 and R5 are business work and do not depend on engineering.

---

## Revision B roadmap (2026-12-10): habit rewards, products, community

Replaces R2–R8 ordering above where they overlap. Each step needs approval. "B0" is a decision gate, not code.

| Step | Work | Depends on | Test gate | Size |
|---|---|---|---|---|
| B0 | Approve: matrix values, retiring streak RP (E2), offer types, `V` per region, community MVP scope | — | Owner sign-off | — |
| B1 | Habit categories: `habit_categories` table + per-category `xp_rules`; Drift `Habits.category` (schema bump + sync); category picker; eligibility section on habit detail | B0, staging DB (D13) | Migration test on staging; Drift migration test; XP per category unit test (`local_xp.dart` mirror) | M |
| B2 | Challenge engine: `rp_rules` kinds + trigger (weekly fitness, weekly tasks, 30-day); meaningful-task rule; highest-tier delta awards; `details` explanations; deactivate streak rules | B1 | SQL tests: 2 check-ins same day = 1 unit; tiers 3/4/5 sum to 20; backfill rejected; task created and done within 1 h = 0 | L |
| B3 | Client: "This week" challenge section on Daily Quests; ledger row explanation sheet; "How rewards work" screen (renders `xp_rules` / `rp_rules`) | B2 | Widget tests; screenshot check | M |
| B4 | Marketplace schema: offer type/category/prices/inventory/fulfilment/regions/terms/disclosure/eligibility/funding; voucher expiry; redemption status; `redeem_offer` checks | B0 | Parallel redeem → inventory never negative; region and eligibility refusals; expired code skipped | M |
| B5 | Store UI: type labels, filters, "For your habits" row, product sheet with image and prices | B4 | Widget tests: discount never shows "Free" | M |
| B6 | Security controls: `audit_log`, `rp_adjust`, rate limits (`open_affiliate_offer`, `share_claim`), timezone-jump flag | B2, B4 | Tests per control | M |
| B7 | Community: posts table + feed view, `share_claim` / `share_challenge`, hide, pseudonym + filter, report/block; feed route + sheet | B4, B6 | RLS tests: no client insert; hidden post invisible; deleted account removes posts | L |
| B8 | Business: legal terms, region rules, ≥1 signed merchant with real codes/images; then flag on for internal testers | B1–B7 | End-to-end redeem of a real code on TestFlight | Business |
| B9 | Affiliate postbacks → status `claimed`/`redeemed`; pilot metrics events | Network chosen | Signature + dedupe tests | M |
| v2 | Health verification + badge; public web feed; free-text posts with moderation | Pilot data | — | L |

Critical path: **B0 → B1 → B2 → B3** delivers visible value without merchants. **B4–B8** turn on the marketplace.

## Progress — 2026-12-10

| Step | State |
|---|---|
| B1 habit categories | **Done.** Migration 016 live; Drift v17 `habits.category`; category + planned-minutes picker in add-habit; reward line on habit detail; local XP per category. |
| B2 RP challenges | **Done.** Migration 017 live (fitness / priority-task weekly tiers, 30-day active days; streak rules inactive). |
| B3 transparency UI | **Done.** "This week" card on Daily Quests (signed-in only), tappable RP-history rows with explanations, `/focus/rewardrules` "How rewards work". |
| B4 marketplace schema | **Applied 2026-12-11; tests passed.** `018_marketplace_listing.sql` (listing columns + honesty constraints, offer_categories, voucher expiry, forward-only redemption status, region/eligibility/inventory checks in `redeem_offer`). Region, expiry, replay, eligibility, inventory, account-age, listing-constraint and forward-status checks passed on production in a rolled-back test. |
| B5 store UI | **Done (works before and after 018).** Type label on every card, category filter, "For your habits" (affordable within one week of max challenge RP), sheet with image, retail/user price, disclosure, instructions, terms, funding source; "Free" only for funded claims at 0. Region sent only for region-limited offers. |
| B6 security controls | **Applied 2026-12-11 (019 + fix 021); tests passed.** `019_security_controls.sql` (needs 018 first): append-only `audit_log` with triggers on merchants/offers/offer_categories/voucher_codes/app_flags/rp_rules (code text never logged); `rp_ledger` UPDATE refused, manual DELETE logged; `private.rp_adjust(user, delta, reason, ticket)` for support corrections; `open_affiliate_offer` limited to 30 new clicks/user/hour (`rate_limited`, translated in app); weekly `tz_jump` risk flag (>14 h offset spread in 7 days, flag only). Tests: `supabase/tests/019_security_controls_test.sql` (self-rolling-back). `share_claim` limit moves to B7. |
| B7 community | **Applied 2026-12-11; tests passed; flag off.** `020_community.sql` (needs 018, 019): ships dark (`app_flags.community = false`, per E8). Posts only via `share_claim(redemption)` / `share_challenge(ledger row)`, no client table grants, no free text; `community_feed` view exposes pseudonym + challenge/offer fields + live claim status, never user ids; hide, report (stored for review), block; generated pseudonym with word filter and case-insensitive uniqueness; 10 posts/user/24 h. App: `/profile/community` screen (pseudonym row lives here, not in edit profile), "Share to community" on the redeem result and on challenge rows in RP history. Tests: `supabase/tests/020_community_test.sql`, `test/community_screen_test.dart`. No unblock in the MVP. |
| B8 | Business work. |
| B9 store in XP | **Applied 2026-12-11; tests passed.** Owner decision: goods cost XP, not RP, and claiming can lower the level. `023_xp_store.sql`: `redeem_offer` debits `user_xp` and writes a negative `xp_ledger` row (event `redeem`); `xp_ledger` allows negatives only for `redeem`/`adjust`; `private.xp_adjust(user, delta, reason, ticket)` for audited grants/corrections; `user_skill_xp` ignores spends, so skill bars show XP earned. `offers.rp_cost`/`redemptions.rp_cost` now hold XP (names kept). RP is still earned by challenges but has nothing to buy (open decision). Tests: `supabase/tests/023_xp_store_test.sql`. App: Rewards shows XP balance/prices; Rewards + Achievements rows sit near the top of Profile. |
| B10 Pro-only claims | **Applied 2026-12-11; tests passed.** Owner decision: tasks, habits, calendar, notes and focus are the free **Basic plan**; claiming goods with XP needs **Pro**. `024_pro_required_to_redeem.sql`: `private.has_pro(uid)` (mirrors `grantsPro` / `ProEntitlement.isActive`) and `redeem_offer` raises `pro_required`. Browsing and affiliate deals stay open. App: Basic sees "Upgrade to Pro to claim" → paywall; paywall and Settings list "Redeem XP for goods"; "Free plan" renamed "Basic plan". Test: `supabase/tests/023_xp_store_test.sql` (Basic and lapsed Pro refused). 018's checks were run once in a rolled-back session and never saved as a file; the saved 019, 020, 023 and 025 tests pass against the live schema (2026-12-11). |
| TestFlight test goods | **Loaded 2026-12-11** from `supabase/seed/test_goods.sql`: "TaskEra Test Shop (not a real store)", five `TEST –` items (50–5,000 XP, 50 dummy codes each, expire after 60 days). Visible to every signed-in user while `rewards` is on. **Remove before launch** with the script in that file; spent XP is not refunded. |
| B11 RP retired | **Applied 2026-12-11; tests passed.** Owner decision: one currency. `025_rp_retired_into_xp.sql` pays every challenge bonus as XP (event `bonus`), moved existing RP into XP, and leaves bonus XP out of skill bars. App: RP balance card (Progress) and stat (Profile) removed; "RP" wording is now XP in 11 languages; Rewards shows CHALLENGE BONUSES. Test: `supabase/tests/025_rp_retired_into_xp_test.sql`. |
| Community on | **2026-12-11** by owner request. `026_blocked_words_extend.sql` extends the English pseudonym filter. Other languages still need lists. |
| Theme-aware menus | **2026-12-11.** Habit long-press menu and the two inbox sheets now use `KaalSheetSurface` + `colors.surf` (were fixed dark). Unused `KaalLongPressMenu` widget deleted. |
| C1 one currency: Coins | **Applied 2026-12-11; tests passed.** Owner decision: one currency named Coins (`architecture/rpg-scoring-design.md`). `027_lifetime_coins.sql`: `user_xp.lifetime_xp` (every ledger row except `redeem`/`shop`, kept by trigger `xp_lifetime`; backfilled) sets the level, `total_xp` stays the spendable balance, so spending never lowers the level. App: level/skills from lifetime, store from balance; every "XP" label is now Coins in 11 languages. Test: `supabase/tests/027_lifetime_coins_test.sql`. |
| C2 scoring gaps closed | **Applied 2026-12-11; tests passed.** `028_sync_window_goal_cap.sql`: habit check-ins pay only when the server first sees them within [log day − 1 h, + 2 days] (`first_seen_at`, as 017); a goal pays only if first seen ≥ 24 h earlier, at most one a day (`goal_complete` daily_cap 100). Rules screen says so in 11 languages. Test: `supabase/tests/028_sync_window_goal_cap_test.sql`. |
| P1 plans: Free / Basic / Pro | **Applied 2026-12-12; tests passed.** Owner decision: Free (ads), Basic (paid, no ads), Pro (everything + Coins + marketplace). `030_plan_tiers.sql`: `pro_entitlements.plan` ('basic'/'pro', default 'pro'); `has_pro` requires plan 'pro'. `validate-purchase` derives the plan from the store-VERIFIED product id (only the 4 Pro ids grant Pro); `razorpay-webhook` writes plan 'pro'; `ai-proxy`'s `grantsPro` rejects Basic. App: `isProProvider` needs plan pro, new `isAdFreeProvider` (any paid plan). Deployed all three functions from the repo — this also shipped the never-deployed repo fixes (see threat model). Tests: `supabase/tests/030_plan_tiers_test.sql`, `test/plan_tier_test.dart`. |
| P2 marketplace Pro-only | **Applied 2026-12-12; tests passed.** `031_marketplace_pro.sql`: `offers.affiliate_url` is no longer readable by clients (column grant + generated `is_affiliate`); `open_affiliate_offer` needs Pro (`pro_required`). Free/Basic still read offers as locked previews. Claims were already Pro-only (024). Own redemptions stay readable after Pro ends. App builds before 1.0.9+68 select `*` from offers and lose the Rewards list until updated. Test: `supabase/tests/031_marketplace_pro_test.sql`. |
| P3 Coins Pro-only | **Applied 2026-12-12; tests passed.** `032_coins_pro_only.sql`: `xp_award`, `rp_credit`, `rp_on_sync` return without paying unless `has_pro`. A lapsed Pro keeps the frozen balance and level. App: Coins/level/quest amounts show for Pro or a frozen balance, others see an upgrade strip. Pending `029` carries the same check. Test: `supabase/tests/032_coins_pro_only_test.sql` (027/028 tests now seed a Pro row). |
| P4 ads for Free | **Built 2026-12-12; not testable off-device.** Ads only on the Free plan (`isAdFreeProvider`). Full-screen only at breaks (focus session saved, last open task done), replacing the tab-switch trigger; first-day hold and 2-hour gap kept; none on onboarding/paywall (no break fires there). UMP consent (EU/UK) then iOS tracking prompt before the SDK starts; Settings → About & Legal → Ad privacy choices reopens it. Rewarded AI-insight video is Free-only. |
| P5 three-plan paywall | **Built 2026-12-12.** Paywall picks Basic or Pro and monthly or annual; Settings lists Free / Basic / Pro. `validate-purchase` refuses to let a Basic result overwrite Pro still being paid. **Needs the owner:** create the 4 Basic store products (see `docs/taskera/product/plans.md`). |

Known limits: task day buckets use UTC; a task undone after being awarded keeps the RP; `kChallenges` is a static mirror of `rp_rules`.

021_audit_cascade_fix.sql: 019 logged a deleted account's ledger rows into `audit_log` (it assumed `pg_trigger_depth() > 1` in an FK cascade; it is 1). Found by the production test; fixed by logging only while the owning account still exists.
