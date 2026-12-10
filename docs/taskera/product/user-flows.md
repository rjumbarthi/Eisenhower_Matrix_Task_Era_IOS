# User Flows — 2026-12-10

Labels: **[V]** verified · **[I]** inference · **[R]** recommendation · **[U]** unknown.

## F1. Simplest path: task or habit → discount

1. The user checks in on a habit (Habits tab). The local Drift row is written and synced through `sync_push` → `sync_items` (`008_sync_items.sql`) **[V]**.
2. The server trigger `xp_award` (`011_xp_engine.sql:132`) writes `xp_ledger` and `user_xp`. The Level strip on Focus updates **[V]**.
3. On the 7th consecutive verified day, trigger `rp_award` (`012_rp_streak_milestones.sql:145`) inserts +100 RP into `rp_ledger` and `user_rp` **[V]**.
4. Profile → Rewards (shown only when signed in and `app_flags.rewards` is on) → the user taps an offer → the sheet shows title, merchant, discount label, description and RP cost **[V]**.
5. The user taps Redeem → `redeem_offer(offer, idempotency_key)` (`014_rewards_marketplace.sql`) runs → the code is shown with a Copy button **[V]**.
6. The code stays listed under "YOUR CODES" **[V]**.

The user takes 3 taps after earning RP. There is no separate wallet, detail or confirmation screen **[R]**.

## F2. Task → XP

Marking a task done syncs. The XP rule depends on the quadrant (Q2 pays most), with a daily cap of 200 **[V]** (`011_xp_engine.sql:36`). Toggling done and undone and done again cannot double-award, because of `unique (user_id, event, source_uid)` **[V]**.

## F3. Focus session → XP

1 XP per minute, capped at 60 per session and 240 per day **[V]** (`local_xp.dart`, which mirrors `xp_rules`).

## F4. Daily quests

Focus → Daily quests card → `daily_quests_screen.dart`. Up to 4 quests are generated on the device from real data (Q2 task, habit, focus minutes, goal task) **[V]** (`lib/domain/quests/daily_quests.dart`). Completing a quest is the underlying action, so XP comes from F2 and F3. Quests pay no bonus, which removes a reason to farm them **[V]**.

## F5. Signed-out user

XP and level are computed locally from Drift data using the same rules (`local_xp.dart`). RP = 0. Rewards are hidden. A note on Life Progress says the progress is stored on this device **[V]**.

## F6. Affiliate partner deal

An offer with `affiliate_url` shows a "Partner deal" pill and an "Open deal" button. `open_affiliate_offer()` logs a click and returns the URL with an opaque `subid`. No RP is spent and no user data is sent **[V]** (`015_affiliate_clicks.sql`).

## F7. Redemption failure states (all server-raised) **[V]**

| Error | Meaning | UI |
|---|---|---|
| `not_signed_in` | No session | Sign-in prompt |
| `rewards_disabled` | Flag off | Rewards hidden; defensive message |
| `account_too_new` | Account < 7 days old | Message |
| `offer_unavailable` | Inactive, expired or merchant off | Message, list refresh |
| `already_redeemed` | One per offer per user | Message |
| `insufficient_rp` | Balance < cost | Message |
| `sold_out` | Voucher pool empty | Message |
| Network retry | Same idempotency key → `replayed: true`, same code, no second debit | Code shown |

**[R]** Gaps:
- Show "N RP more needed" before the user taps, using the balance already shown in the header.
- Show voucher expiry and usage instructions after redeeming, once those fields exist.

---

## Revision B flows (2026-12-10). All proposed, nothing built yet unless noted

**A. Running habit → weekly challenge → RP.** Add habit → category "Run", 20 min planned → the habit detail shows "10 XP per run · counts toward Weekly fitness". Check in on Mon/Wed/Fri → each syncs → the server counts 1 unit per day → on the 3rd day the ledger gets **+10 RP** ("Weekly fitness, 3 sessions") → a toast says "Weekly fitness: 10 RP · 1 more session for 15". A 4th day adds +5 (total 15, the highest tier). Two check-ins on the same day still count once.

**B. Gym habits → equipment offer → redeem.** Rewards → "For your habits" shows fitness_equipment offers → the sheet shows the offer type label (e.g. *Discount, merchant-funded*), the discount, RP cost, terms and region → Redeem → `redeem_offer` checks flag, region, eligibility, balance and inventory → the code and instructions are shown → the user applies the code on the merchant's site. The merchant ships; TaskEra never sees an address.

**C. Walking challenge → partner discount → running shoes.** Completing the 30-day challenge (12 active days) gives +40 RP and makes offers with `eligibility.challenge = monthly` redeemable → the shoes offer (type shown, e.g. *User-paid: you pay the disclosed price after the discount*) → redeem → code. The card shows "Free" only for a funded claim with `user_price = 0`.

**D. Share a real claim.** On the redeem result sheet: "Share to community" (off by default) → the preview shows exactly what will be public (pseudonym, challenge, reward, RP, offer type, disclosure, status "Code issued") → confirm → `share_claim(redemption_id)` creates the post from server records → it can be hidden later from the feed or the profile.

**E. Understand a ledger row.** Rewards → RP HISTORY (built) → tap a row → a sheet shows the rule, period, counted units and tier, or the offer redeemed, plus a link to "How rewards work" and "Something wrong? Contact support". Corrections appear as a new row; the original row is never edited.
