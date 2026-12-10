# Rewards System Design: as built, plus proposed additions — 2026-12-10

The original design is in `docs/progression_rewards_data_model.md`. This document records what shipped and what is proposed. **Nothing in the "Proposed" section has been applied.**
Labels: **[V]** verified · **[I]** inference · **[R]** recommendation · **[U]** unknown.

## 1. Two currencies, never connected [V]

| | XP | RP |
|---|---|---|
| Purpose | Levels, skills, frames | Unlock eligible discounts only |
| Earned by | Tasks, habits, focus, goals (`xp_rules`) | Verified habit streaks 7/30/90 days (`rp_rules`) |
| Ledger | `xp_ledger` (append-only) | `rp_ledger` (append-only) |
| Balance | `user_xp.total_xp` | `user_rp.balance` (never negative) |
| Spendable | No | Only through `redeem_offer` |
| Cash value / transfer | None | None. No withdrawal or transfer function exists |
| Conversion | No XP→RP path exists in the schema | — |

Sources: `supabase/migrations/011_xp_engine.sql`, `012_rp_streak_milestones.sql`.

## 2. How RP is earned [V]

- Trigger `rp_award` runs on `sync_items` insert or update of habit logs (`012:145`).
- `private.rp_walk` walks back day by day. Every day must have `first_seen_at` (server clock) within [day start − 1 h, day end + 2 days]. Back-filled and pre-logged days don't count.
- Cap: key = `rule:window`, so there is one award per rule per N-day window **across all habits**. The maximum per window is 100 (7d), 300 (30d) and 750 (90d).
- Historical logs from before migration 010 earn nothing, because they can't be verified.

## 3. How RP is spent [V]

`public.redeem_offer(p_offer uuid, p_idempotency_key text)` (`014:80-137`) runs as one transaction:
1. `auth.uid()` must be present. The key must be 8–100 characters.
2. `app_flags.rewards` must be true.
3. The account must be at least 7 days old.
4. **Replay:** if a redemption already exists with the same key, return the same code with `replayed: true`.
5. `offers … for update`. The offer must be active and in date, and its merchant active.
6. One redemption per offer per user.
7. `user_rp … for update`. Balance must be ≥ `rp_cost`.
8. Take one voucher: `voucher_codes … for update skip locked`, otherwise `sold_out`.
9. Mark the voucher issued, debit `user_rp`, insert the `redemptions` row, and insert the ledger debit (`redeem:<id>`).

Concurrency: row locks on the offer and the balance, and `SKIP LOCKED` on vouchers. Parallel redeems by one user serialize on the balance lock. Different users never receive the same code.

## 4. Affiliate [V]

`offers.affiliate_url` (https only). `open_affiliate_offer()` inserts `offer_clicks` (server-only table) and returns the URL with `subid=<click id>`. **No postback receiver exists**, so conversions are not tracked yet (`015:8-10`).

## 5. Funding model [I]/[R]

- Discounts are funded by merchants, who supply codes, or by affiliate networks, which pay a commission to TaskEra. TaskEra pays nothing per redemption.
- Revenue from affiliate commissions is **[U]** until a network is signed.
- **[R]** Only load codes that a merchant has agreed to in writing. Size `rp_cost` so that one 30-day streak (300 RP) roughly covers one mid-tier offer. **These numbers are experimental and need approval.**

## 6. Proposed additive changes (not applied; need approval)

Migration `016_offer_details.sql` would be additive only, so existing rows stay valid:

| Change | Why |
|---|---|
| `offers.category text` (check against a small list) | Filtering in the store, and matching offers to goal categories |
| `offers.terms text not null default ''` | The brief requires the real offer terms to be shown |
| `offers.instructions text` | "How to use this code" |
| `offers.regions text[]` | Region eligibility. `redeem_offer` checks it once the profile region exists **[U]** |
| `voucher_codes.expires_at timestamptz` | Voucher validity shown in YOUR CODES. `redeem_offer` skips expired codes |
| `redemptions` view exposing the voucher `expires_at` | Expiry shown in the client without granting access to `voucher_codes` |

The UI addition (no new route) would be an **RP HISTORY** section on `rewards_screen.dart`, reading `rp_ledger` (already SELECT-granted, `012:62`).

### Optional: RP expiry (decision D1)

If approved, a nightly `pg_cron` job would insert negative `expiry` ledger entries for RP older than N months that hasn't been spent (FIFO). The ledger stays append-only. This is not recommended for the MVP: with no live offers, RP that expires is RP users could never have spent.

## 7. Achievements persistence (v1.1)

Proposal: `user_achievements (user_id, achievement_id, unlocked_at, unique(user_id, achievement_id))`, written by a trigger. The current derived logic in `achievements_screen.dart` would become the definition source. This would give unlock dates and history.

---

# Extension B — Habit categories, challenges, product marketplace (2026-12-10)

Proposed only. **Nothing below is applied.** Economics: `reward-economics.md`. Community: `../product/community-and-transparency.md`.

## B1. Gaps in the current data [V]

| Need | Today |
|---|---|
| Habit category (walk / run / gym / read …) | `Habits` has no category column (`lib/data/tables/habits_table.dart`) |
| Session duration | `HabitLogs` is binary (habit + day + skipped). Only the planned `Habits.durationMinutes` exists |
| "Meaningful priority task" | Tasks have `quadrant`, `priority` P1–P4, `createdAt`, `doneAt` (`tasks_table.dart`), so this can be derived server-side |
| Goal milestones | `Goals.milestones` is free text; only `goal_complete` earns XP |
| Device verification | None. No HealthKit / Health Connect dependency in `pubspec.yaml` |
| Challenge RP | `rp_rules.kind` check allows only `'streak'` (`012:26`) |

## B2. Habit categories (configurable) [R]

```
habit_categories (server, client-readable)
  id text pk            -- 'walk','run','jog','cycle','yoga','stretch','strength','gym',
                        -- 'read','study','skill','language','prof_dev',
                        -- 'meditate','journal','sleep','routine',
                        -- 'morning_plan','deep_work','weekly_plan','other'
  group text            -- fitness | learning | wellbeing | productivity
  xp_rule_id text       -- → xp_rules (per-category XP; brief values are [A])
  rp_challenge text     -- 'fitness' | null  (null = earns XP only, never RP)
  min_minutes int       -- planned duration required to qualify (e.g. walk 30); null = any
  active bool
```
- Client: Drift `Habits.category TEXT NULL` (schema bump + `sync_items` payload). The add/edit habit screen gets a category picker. Existing habits default to `other` (XP only).
- **Self-reported only:** a check-in qualifies if the habit's category is RP-eligible and its planned `durationMinutes ≥ min_minutes`. Doing longer or harder never earns more.
- `habit_logs` gains `source text default 'self'` (`'health'` reserved). A verified badge renders only when `source = 'health'`, which nothing produces in the MVP.

## B3. Challenge engine (server trigger, same pattern as 011/012) [R]

`rp_rules` becomes:
```
rule_id, kind ('streak'|'weekly_count'|'monthly_active_days'), challenge ('fitness'|'tasks'|'any'),
threshold int, points int, period ('week'|'30d'), active
seed [A]: fitness 3→10, 4→15, 5→20 · tasks 3→5, 5→10 · any 12 active days/30d → 40
```
- **Counting:** one qualifying unit per challenge per **local day** (so 5 sessions need 5 different days, and rest days are built in). Uses the same `first_seen_at` window as 012, so back-filled days never count.
- **Highest tier only, no stacking:** on crossing a tier, award `tier_points − already_awarded_this_period`. Idempotency key `challenge:period_start:tier`. Totals per week equal the highest tier reached (max 20 / 10).
- **Meaningful priority task** (server-derived, no client flag): quadrant 2 **or** priority P1/P2, and `doneAt − createdAt ≥ 1 h`, and at most 2 per local day count toward the challenge. This blocks create-and-tick and splitting one task into many. Creating or deleting tasks never earns anything.
- **Monthly:** rolling 30-day window from the user's first qualifying day; "active day" = ≥1 qualifying habit or task unit.
- **Corrections:** `private.rp_adjust(user, delta, reason, ticket)` callable only by the service role. It writes a `correction` ledger row plus an `audit_log` row. There are no retroactive automatic awards.
- **Explanations:** every award's `details` carries `{challenge, period_start, counted_units, tier}` for the ledger sheet.

## B4. Marketplace listing schema (extends `offers`, `014`) [R]

| Column | Type | Notes |
|---|---|---|
| `offer_type` | enum `discount`/`affiliate`/`sponsored`/`funded_claim`/`user_paid` | Required, shown as a label on every card |
| `category` | text → `offer_categories` (fitness_equipment, walking_running, fitness_tech, fitness_essentials, …) | Filters + recommendations |
| `image_url` | text (https, merchant-supplied) | Stored in Supabase Storage after review **[R]** |
| `retail_price`, `user_price`, `currency` | numeric, numeric, char(3) | `retail_price` null unless verified by the merchant; `user_price` required for `user_paid` |
| `discount_value`, `discount_kind` (`pct`/`fixed`) | | Replaces the free-text `discount_label` (kept for display) |
| `inventory_total` | int null | Null = unlimited codes; for claims = funded units |
| `fulfilment` | enum `merchant_code`/`merchant_ships` | **[R]** TaskEra never collects addresses or ships |
| `regions` | text[] | Checked in `redeem_offer` against the profile region **[U]** |
| `terms`, `instructions`, `disclosure` | text | `disclosure` required for sponsored/affiliate |
| `eligibility` | jsonb e.g. `{"challenge":"fitness","completed_in_days":30}` | Checked server-side in `redeem_offer` |
| `funding_source`, `funding_ref` | enum + text | For the transparency screen and audits |

`voucher_codes`: add `expires_at`. `redemptions`: add `status` (`unlocked`/`claimed`/`delivered`/`redeemed`/`expired`). The status only moves forward through merchant postback or admin action.

**"Free product" rule:** the client renders "Free" only when `offer_type = 'funded_claim'` and `user_price = 0`. A discount never renders as free.

## B5. Recommendations [R]

A static map `offer_categories.habit_categories text[]` (walk → walking_running; run/jog → walking_running; gym/strength → fitness_equipment; yoga/stretch → fitness_equipment, mats). The Rewards screen shows a "For your habits" row, but only offers the user can already afford or is within one week of affording. There are no push notifications or countdowns, and no "only N left" unless `inventory_total` is real and below 10.
