# TaskEra RPG Scoring & Coin Economy — Design

Date: 2026-12-11 · Status: **approved 2026-12-11. C1 (lifetime Coins + rename) and C2 (sync window, goal cap) applied; C3–C10 not started.**
Labels: **[V]** verified in repo or live DB · **[I]** inference · **[R]** recommendation · **[U]** unknown · **[EXP]** experimental TaskEra value — tunable, *not* a verified Lovelace value. No Lovelace branding, art, formulas or implementation are used; only generic RPG mechanics.

## Owner decision (2026-12-11): one currency — **Coins**

There is **one** currency, called **Coins**. There is no separate XP, RP or virtual-coin balance.

| | |
|---|---|
| Earned by | Real actions: tasks, habits, focus, goals, streaks, quests, weekly challenges |
| Lifetime Coins | Every Coin ever earned. **Sets the level** and skills. Never goes down (only a support correction can lower it). |
| Coin balance | Lifetime minus spent. **Spent on** virtual cosmetics (any plan) and partner goods (**Pro only**, 024). |
| Never | Bought with money, converted to cash, transferred or sold |

**What this changes from today [V]**
- Today the single currency already exists, but it is called XP. Migration 023 made it spendable, and 025 folded RP into it.
- The **only real change** is that the level must come from *lifetime* Coins, not the balance. Today a claim lowers the level, because `user_xp.total_xp` is both the level and the balance.
- **Server:** add `user_xp.lifetime_xp`. It increases on every award and never on a `redeem`. One-time backfill: the sum of positive ledger rows. Table and column names stay as they are (internal only).
- **App:** the level and skills read `lifetime_xp`, and the store reads the balance. Every "XP" label becomes **"Coins"** in all 11 languages. RP-only screens are already gone (025).
- Energy is not a currency; it stays deferred (§8).

---

## 1. Task scoring

**Exists [V]:** pays by quadrant (Q1 10, Q2 15, Q3 5, Q4 2, none 5); 200 a day; one award per task uid. **Gaps:** no difficulty field; no minimum task age; un-ticking keeps the award.

**Proposed:** difficulty is derived on the server from the user's existing time estimate (`timeAllocatedMin`), so nobody can choose their own reward.

| Difficulty | Estimate | Coins [EXP] | Min time between create and done [EXP] | Max counted per day [EXP] |
|---|---|---:|---|---:|
| Quick | ≤ 15 min | 5 | none | 10 |
| Normal | 16–60 min / unset | 10 | 10 min | 8 |
| Difficult | 61–180 min | 20 | 1 h | 3 |
| Major | > 180 min | 35 | 3 h | 1 |

- **Quadrant multiplier [EXP]:** Q2 ×1.2, Q1 ×1.0, Q3 ×0.8, Q4 ×0.5.
- **Daily task cap:** 200 [EXP].
- **Once per completion:** key `task_done:<uid>`. Recurring tasks use `task_done:<uid>:<local due date>`.
- **Delete and recreate, or splitting into trivial tasks:** bounded by the per-tier counts, the minimum ages and the cap (20 Quicks pay at most 50).
- **Reversal:** un-ticking within 24 h writes a negative `reversal` row; after 24 h the Coins stay.

## 2. Habit scoring

**Exists [V]:** 19 categories pay 4–10; cap 150 a day; one check-in per habit per day.

| Habit | Qualifies when | Coins [EXP] | Counts for the weekly fitness challenge |
|---|---|---:|---|
| Walking | 20–30+ min | 10 | yes |
| Running / jogging | 20–30+ min | 12 | yes |
| Gym / strength | session | 12 | yes |
| Cycling | ≥ 20 min | 10 | yes |
| Yoga | ≥ 20 min | 8 | yes |
| Reading | 20 min | 8 | no |
| Studying / skill / language | 30 min | 10 | no |
| Meditation | 10 min | 5 | no |
| Journaling | done | 5 | no |
| Stretching, sleep, routine, other | done | 4 | no |

- **One award per habit per local day.** No bonus for longer or harder sessions, ever.
- **Types:** binary, duration (≥ the category minimum), quantity (pays when the target is met), frequency (N a week), scheduled (only scheduled days count for streaks), flexible.
- **Sync window:** pays only if the check-in reaches the server within [day − 1 h, day + 2 days]. **Gap today: only challenges check this.**
- **Rest days** are neutral: they never break a streak and never pay.
- **Verification:** "Verified" shows only for `source = device` rows. None exist today, so no badge appears.

## 3. Focus scoring

**Exists [V]:** 1 a minute, at most 60 a session, 240 a day.

| Completed session | Coins [EXP] |
|---|---:|
| < 20 min | 0 |
| 20–44 min (25-min pomodoro) | 10 |
| ≥ 45 min (50-min block) | 20 |
| Daily milestone: 100 focused minutes | +15 |

Daily focus cap: 80 [EXP].

**Anti-fake rules:**
- A session can't end after the server receives it.
- **Sessions can't overlap** in wall-clock time.
- Paused time doesn't count, and restarts must reach 20 minutes again.
- Key `focus:<uid>`.

## 4. Streaks

| Milestone | Coins [EXP] |
|---|---:|
| 3 days | 10 |
| 7 days | 30 |
| 14 days | 60 |
| 30 days, then every 30 | 150 |

- **Per habit:** scheduled days only. **Daily streak:** any eligible action that day. **Weekly / monthly consistency:** active days. **Personal best:** display only.
- **Once per cycle:** key `streak:<habit>:<start day>:<milestone>`, plus the 012 rolling guard against late syncs [V].
- **One shield a week [EXP]**, using the existing "Streak protect". Shields are never sold.
- **Never lose earned Coins:** a broken streak only resets the counter. No shame copy.

## 5. Quests and challenges

| Type | Examples | Coins [EXP] |
|---|---|---|
| Daily (3) | 1 priority task · 1 focus session · walk 20 min · read 20 min | 15 each |
| Weekly | 3 gym sessions · walk 5 days · 5 focus sessions · read 4 days | 50 |
| Weekly fitness challenge (exists, 017) | 3 / 4 / 5 sessions | 10 / 15 / 20, highest tier only |
| Weekly priority tasks (exists) | 3 / 5 | 5 / 10 |
| Monthly | 20 active days in 30 (exists) | 40 |
| Goal completed | goal ≥ 24 h old, max 1 a day | 100 |
| Sponsored | per campaign, funded by the sponsor | per campaign |

- Quests are versioned rows (`quest_defs`), evaluated on the **server**.
- **Key:** `quest:<id>:<period start>`, so each quest pays once per period.
- The client shows progress only.

## 6. Level progression (from lifetime Coins)

`next(L) = 100 + 25 × (L − 1)` [EXP]; `cum(L) = 100(L−1) + 12.5(L−1)(L−2)`.

| Level | Next | Cumulative | Days at ~100 a day [I] |
|---:|---:|---:|---:|
| 2 | 100 | 100 | 1 |
| 10 | 325 | 1,800 | 18 |
| 20 | 575 | 6,175 | 62 |
| 50 | 1,325 | 34,300 | 343 |

- **Today [V]:** `50·(L−1)·L`, so level 20 takes 19,000 (about 3× slower).
- The new curve lives in one SQL function plus the Dart function, with a shared test vector.
- **Level-up:** animation, unlocks (frames at 5/10/20/30 exist), achievement toast.
- **Spending never lowers the level.**

## 7. Spending Coins

| | Virtual shop | Partner marketplace (exists) |
|---|---|---|
| Goods | Pets, avatar, outfits, equipment, accessories (cosmetic only, no scoring effect) | Discounts, affiliate, sponsored, partner-funded, user-paid offers (018 types, honesty rules [V]) |
| Prices [EXP] | Common 30–60 · rare 150–300 · pet 400 · pet accessory 40–80 | Owner-set per offer, from the value of a Coin (§10) |
| Gates | none | Pro, account ≥ 7 days, region, inventory, one claim per offer |
| Screen | new `/profile/character` | `/profile/rewards` |

Purchases are idempotent and row-locked, and the balance never goes negative (the `redeem_offer` pattern [V]). Cosmetics are refundable within 24 h if unused [R]. "Free" shows only with confirmed funding, inventory and fulfilment.

## 8. Energy — deferred [R]

Energy isn't a currency. It's only useful once pets and adventures exist. When it ships:
- **Maximum 10**, refilled in full at local midnight.
- **Earned** at +1 per real action; **spent** at 1 per pet interaction and 3 per adventure.
- It **never** gates tasks, habits, focus, Coins, quests or streaks.
- No notifications. Pets never sicken; they only rest.

## 9. Character and pets

- Level unlocks character tiers; Coins buy cosmetics.
- Pets grow with achievements and level, not with daily logins.
- Mood reflects the last 7 days, gently.
- Everything can be hidden ("Show character & pet" in Settings).

## 10. Economics [I]

Partner goods are the only real cost, so the **Coin value V** (per region, decision E5 [U]) and the caps decide the budget.

- **Earning ceiling per account:**
  - capped sources ≈ 150 + 200 + 80 + 100 = **530 a day**;
  - plus quests and challenges ≈ 45 + ~20 a day.
  - Typical [I]: 80–150 a day.
- **Rule:** goods are priced so that a month at the ceiling costs less than one Pro month of margin, unless a merchant or sponsor funds it. Pro-only claims tie the cost to revenue.
- **Prefer** merchant-funded discounts (cost ≈ 0) and sponsored challenges.
- **Monthly review:**
  - Coins issued and spent, split between shop and goods;
  - the top 1 % of earners (an abuse signal);
  - cost per Pro user.

## 11. Database and backend

This reuses the existing pattern [V]: sync rows → SECURITY DEFINER trigger → append-only ledger → balance. Clients have SELECT only and never send amounts.

| Object | Change |
|---|---|
| `user_xp` | add `lifetime_xp` (level source); `total_xp` = spendable balance |
| `xp_rules` | `version`, `effective_from`, difficulty, minimum age, per-day count; audit trigger |
| `xp_ledger` | events `streak`, `quest`, `reversal`; `details` holds the rule version and reason |
| `private.xp_evaluate` | difficulty from the estimate, minimum ages, sync window, focus overlap, goal cap |
| `rp_*` (017 challenges) | keep the bookkeeping; payouts already mirrored as Coins (025) |
| `quest_defs`, `streak_state` | new |
| `cosmetic_items`, `user_cosmetics`, `buy_cosmetic(item, key)` | new; spends `total_xp` with an `xp_ledger` `shop` row |
| `level_for_xp(bigint)` | new SQL twin of the Dart curve |

Rule changes add a version and never edit history. "How rewards work" reads the live rules (today it uses static Dart mirrors [V]).

## 12. Anti-cheat (adds to rewards-threat-model.md)

| # | Threat | Control |
|---|---|---|
| G1 | Self-chosen difficulty | Derived from the estimate on the server + counts + minimum ages |
| G2 | Splitting / create-and-tick | Counts, minimum ages, cap |
| G3 | Tick/untick farming | 24 h reversal |
| G4 | Fake focus | Overlap and future checks, 20-min minimum |
| G5 | Back-dated habits | 2-day sync window |
| G6 | Goal flips (**unlimited today**) | ≥ 24 h old, max 1 a day |
| G7–G8 | Streak / quest replay | Cycle and period keys |
| G9 | Shop / claim races | Row lock + idempotency key |
| G10 | Multi-account farming | 7-day age, Pro, one claim per offer; `redeem_offer` should check `risk_flags` [R] |
| G11 | Insider rule edits | Audit triggers on `*_rules`; Supabase 2FA |

## 13. UI (existing design system, six tabs unchanged [V])

| Element | Where |
|---|---|
| Coin balance + level ring | Focus Level strip, Profile card, `/focus/progress` (relabel) |
| Lifetime Coins / next level | Progress hero |
| Daily / weekly quests | `/focus/quests` (extend) |
| Streak milestones | Habit detail + Progress card |
| Character, pets, shop | new `/profile/character` |
| Partner goods | `/profile/rewards` (exists) |
| History | Rewards → one Coin history with "why" sheets |
| Celebrations | level-up / achievement overlay, reduce-motion aware |

Uses `CardSection`, `KaalPill`, `KaalProgressBar`, `ProgressRing`, `LinkRow` and `KaalSubHeader`; no token, font or spacing changes.

## 14. Test cases

1. A duplicate sync pays once; recurring occurrences pay once each.
2. Quick ×11 → the 11th pays 0; a Major ticked 1 h after creation pays 0.
3. Untick within 24 h → reversal; after 24 h the Coins stay.
4. Overlapping 50-minute sessions pay once; 19 minutes pays 0.
5. A habit synced 3 days late pays 0 and doesn't extend the streak.
6. Streak 7 is paid once despite a late sync shifting the start.
7. A shield covers 1 missed day, not 2.
8. A quest re-synced pays one bonus.
9. **A claim lowers the balance, not the level or the lifetime total.**
10. Concurrent purchases ×10 → 1 success; the balance never goes negative.
11. SQL and Dart level curves agree for L1–200.
12. A rule version change leaves old rows intact.
13. Goal flipped twice in a day → 100 once.
14. Signed out: local Coins only; no claims.

## 15. Roadmap (after approval)

| Step | Scope |
|---|---|
| C1 | `lifetime_xp` + backfill; level from lifetime; rename XP → Coins in the UI (11 languages) |
| C2 | Close gaps G5, G6 (sync window, goal cap) |
| C3 | Task difficulty, minimum ages, counts, reversal |
| C4 | Focus tiers + overlap check |
| C5 | New level curve |
| C6 | Streak milestones + shield |
| C7 | Server quests, rule versioning, history "why" |
| C8 | Virtual shop + character screen |
| C9 | Pets + energy (flagged, later) |
| C10 | Economics review |

## 16. Owner decisions still open

| # | Question | Recommendation |
|---|---|---|
| O1 | Keep Pro required for partner goods (not for the shop)? | Yes |
| O2 | Adopt the new level curve (levels jump up)? | Yes, with a one-time note |
| O3 | Coins ever purchasable with money? | Never |
| O4 | Pets and energy now or later? | Later |
| O5 | Value of 1 Coin per region + monthly goods budget | Owner + finance |
