# Plans: Free, Basic, Pro (decided 2026-12-12)

| | Free | Basic | Pro |
|---|---|---|---|
| Price | $0 | $0.99/month or annual | $4.99/month or annual (existing) |
| Ads | Yes (full-screen at breaks) | No | No |
| Core app (tasks, habits, calendar, notes, own AI key) | Yes | Yes | Yes |
| Coins, levels, challenge bonuses | **No** | **No** | Yes |
| Marketplace (claims, partner links, codes) | Locked preview | Locked preview | Yes |
| Managed AI, widgets, export, Gmail sync, themes | Pro perks unchanged | No | Yes |
| Rewarded video for one AI insight | Yes | No | No |

## Rules
- **Plan source of truth:** `pro_entitlements.plan` ('basic' | 'pro'), written by `validate-purchase` from the store-VERIFIED product id (only the four Pro ids grant Pro). `private.has_pro()` and the app's `isProProvider` require plan 'pro'. `isAdFreeProvider` is any active paid plan.
- **When Pro ends:** earning stops; Coin balance and level are kept (frozen); claimed codes stay valid and readable; a claim after expiry is refused with nothing spent.
- **Ads:** none on day one; at most one full-screen ad per 2 hours; only at breaks (focus session saved, last open task finished); never during a focus session, onboarding or the paywall. EU/UK consent via UMP, then the iOS tracking prompt, before any ad SDK starts.
- **Android double-subscribe guard:** a Basic result never overwrites Pro the user is still paying for.

## Owner checklist (store and consoles)
1. App Store Connect, same subscription group as Pro: `com.port443.kaal.basic.monthly`, `com.port443.kaal.basic.annual`.
2. Play Console, same group: `kaal_basic_monthly`, `kaal_basic_annual`.
3. Set prices ($0.99/month; choose the annual price).
4. AdMob → Privacy & messaging: create and publish the EU consent (UMP) message.
5. Update App Store privacy label and Play Data safety form for ads and tracking (Free plan).
6. Add the `GOOGLE_PLAY_SERVICE_ACCOUNT` secret to Supabase (Play Console service account with purchase-verification access). **Android purchases of any plan cannot activate until this exists.**

## Simple Coins (migration 036, owner decision 2026-12-12)
- **Earn:** finish a task or a habit check-in, get 5 Coins. Nothing else pays: focus minutes, goals, streak milestones and weekly challenges are switched off. Past Coins are kept.
- **Limit:** 350 Coins a month (70 completions).
- **Spend:** Marketplace. Also kept: Coin bank and weekly leaderboard.
- **Removed from the app:** levels, the Your progress screen, skills, avatar level frames, Daily quests and challenge bonus history. The server keeps the old data and functions, so this can be reversed.

## Bank claims, intro slide and tester builds (038)
- **Claims:** no daily or amount limit. A Pro member at 350 claims the whole bank balance, first come. Unclaimed Coins pile up.
- **No expiry:** Coins carry over month to month; only earning is capped. Offers must stay valid long enough to save for (TEST goods: end of 2028, migration 039).
- **Intro:** a "Coins & rewards" slide is shown before onboarding.
- **TestFlight:** every new build replays the slides and onboarding (detected by the sandbox receipt; App Store installs are unaffected). Sign-in is kept.

## Coin bank and weekly leaderboard (migration 033)
- **Monthly cap (035, replaces 033's 300 a day):** 350 Coins a month from activity (tasks, habits, focus, goals), on top of each rule's own daily cap. Challenge bonuses and bank claims sit outside it. Months are UTC.
- **Bank (037):** every Pro member is entitled to 350 a month. When a month ends, whatever each did not earn goes to the bank, including members who earned nothing. No size limit, no expiry. Rolled up the first time anyone opens it after the month ends (December's lands on 1 January).
- **Cost ceiling:** every entitled Coin can end up redeemed, so the liability is up to 350 Coins (US$3.50) per Pro member per month, against US$4.99 less store commission.
- **Claim:** a Pro user who reached 350 this month can claim the balance (038), first come, until the bank is empty. Claims count as earned (balance, level, leaderboard) but not toward any skill. Needs the `community` flag.
- **Leaderboard:** Coins earned this week (Monday UTC reset), top 50 plus your own row. Opt-in, pseudonyms only, any signed-in user can view it, only current Pro members appear.
- **Tested:** `supabase/tests/033_coin_bank_leaderboard_test.sql`. 
- **Also changed:** `029_task_difficulty.sql` (still unapplied) now carries the same cap so it will not undo 033.

## Marketplace pricing and art
- **Rate:** 100 Coins = US$1 (US$50 = 5,000 Coins). At 350 a month that is about US$3.50 a month, so the US$50 items take about 14 months and small ones 1-4. Migration 035 prices (all TEST, none real): planner notebook 500, running socks 600, jump rope 800, paperback 800, resistance bands 1,000, water bottle 1,200, focus timer 1,500, foam roller 1,800, yoga mat 2,000, meditation cushion 2,000, reading lamp 2,200, bike lights 2,500, dumbbells 3,000, running shoes 5,000, smart watch 6,000.
- **Relevance:** each good sits in a category mapped to habits (walk/run, strength/yoga/stretch, cycle, read/study, meditate, plan/focus), so it surfaces next to the habits that earn it. 035 adds the Planning & focus category.
- **Art:** bundled illustrations in `assets/products/` (smart watch, yoga mat, water bottle, running shoes), matched on the offer title. A partner `image_url` always wins. Real photos need files from you or the merchant.
- **Gift cards (Amazon, Apple, Google):** not added. They need a signed supplier or distributor to issue real codes; we do not list them until that exists.
- **Settings:** the Marketplace row opens the page directly.

## Console answers (paste-ready; verify against each console's current form)
**App Store privacy label (Free plan ads via AdMob):** Data used to track you: *Identifiers → Device ID* (advertising identifier), purpose *Third-party advertising*. Data linked to you: none added by ads. Usage data / diagnostics: *Product interaction* (AdMob, not linked to identity). Keep the existing entries for account, content and analytics. Tracking prompt text already in Info.plist.

**Play Data safety:** Collected and shared with Google AdMob: *Device or other IDs* (advertising ID) and *App activity → app interactions* and *Diagnostics*, purpose *Advertising or marketing*, not required to use paid plans, encrypted in transit, no deletion exemption. Declare the Advertising ID permission in App content → Ads (app contains ads: **Yes**).

**AdMob consent message:** Privacy & messaging → European regulations → create a message for the iOS and Android apps, include "Consent" and "Do not consent" options and the partner list you accept, then *Publish*. Without a published message the form never appears and EU/UK traffic gets no ads.

**Google Play verification key:** Google Cloud → create a service account in the project linked to Play, download a JSON key; Play Console → Users and permissions → invite its email with *View financial data* and *Manage orders and subscriptions*; then `supabase secrets set GOOGLE_PLAY_SERVICE_ACCOUNT='<json>'` (never commit it).

## Known limits
- Android Basic → Pro now replaces Basic in place (prorated). If Play has not yet replayed the old purchase to the app, the app asks it to (a 3-second wait), and on failure falls back to a plain purchase; the server guard still keeps Pro safe.
- Ads/consent code cannot be exercised by unit tests; verify on a real device (Free account) before release.
- Basic/Pro product pricing in the paywall comes from the store, never hardcoded.
- Ad breaks fire on: a focus session saved, the last open task done, or the last open item of a custom list done.
