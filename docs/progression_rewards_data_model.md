# Progression & Rewards — Data Model (Phase 1 design)

Status: **design, approved for Phase 1; no tables created yet.** Tables land in
the phase that first needs them (XP → Phase 2, quests → 3, RP → 4, …).
Database: Supabase project `TaskEra` (`dutlcoxtxmnqektttffg`), schema `public`,
shared app identity `com.port443.kaal`.

## 0. Principles

1. **XP and Reward Points (RP) are separate currencies.** No table, function or
   rule converts XP → RP. RP is not money: no cash-out, transfer or sale.
2. **The server is authoritative for anything with value.** The client may
   *predict* XP for instant feedback; only ledger rows count. RP is server-only.
3. **Append-only ledgers + idempotency keys.** Balances are sums. Every award
   has a natural unique key, so replays, retries and multi-device sync can never
   double-award.
4. **Reuse the sync stream as the event source.** No new client event pipeline:
   every habit check-in, focus session and task completion already reaches
   `public.sync_items` (migration 008). Eligibility uses the server clock
   `sync_items.first_seen_at` (migration 010), never the client's `updated_at`.
5. **Config, not code.** All earning/redemption values live in rule tables.

## 1. Event source (exists)

`public.sync_items (user_id, uid, kind, data jsonb, updated_at, deleted, seq, first_seen_at)`

| kind | uid | data used | meaning |
|---|---|---|---|
| `habit_logs` | `habit_logs:<habit uid>\|<log_date>` (natural) | `habit_id`, `log_date`, `is_skipped` | one check-in per habit per day |
| `focus_sessions` | random | `duration_seconds`, `completed`, `started_at`, `task_id` | a focus/pomodoro session |
| `tasks` | random | `is_done`, `done_at`, `quadrant`, `priority` | task completion |
| `goals` / `goal_task_links` / `goal_habit_links` | random / natural | `progress_pct`, links | goal progress |

Known gaps to close before RP (Phase 4): unchecking a habit sets
`deleted=true` and re-checking revives the same uid, so `first_seen_at` is the
*first* check time — fine for anti-backfill, but RP must also require
`deleted=false` at evaluation time. Pomodoro sessions are not yet written to
`focus_sessions` on every path (see audit §4).

## 2. Progression (XP) — Phase 2, 3, 6, 7

```
xp_rules            (rule_id text pk, kind text, points int, daily_cap int,
                     active bool, params jsonb, updated_at)
xp_ledger           (id bigint identity pk, user_id uuid fk auth.users,
                     rule_id text fk xp_rules, source_uid text, points int,
                     skill_id text null, awarded_at timestamptz default now(),
                     unique (user_id, rule_id, source_uid))         -- idempotency
user_progress       VIEW: user_id, total_xp = sum(points), level = f(total_xp)
quest_templates     (id, title_key, rule jsonb, skill_id, weight, active)
daily_quests        (user_id, quest_date date, slot smallint, template_id,
                     target jsonb, pk (user_id, quest_date, slot))
quest_completions   → recorded as xp_ledger rows with rule_id 'quest:<template>'
                     and source_uid '<quest_date>:<slot>'
skills              (id text pk, name_key, goal_category, parent_id)
achievement_defs    (id text pk, rule jsonb, xp int, hidden bool)
user_achievements   (user_id, achievement_id, unlocked_at, pk (user_id, achievement_id))
avatar_items        (id, slot, unlock_level int, asset)
user_avatar         (user_id pk, equipped jsonb)
```

**Award path:** an `AFTER INSERT OR UPDATE` trigger on `sync_items` calls
`private.xp_evaluate(new)` (SECURITY DEFINER, `search_path=''`), which inserts
ledger rows `ON CONFLICT DO NOTHING`. Synchronous, idempotent, no edge function.
Daily caps are enforced inside `xp_evaluate`. Clients get `SELECT` on their own
ledger/progress rows only; no insert/update/delete grants.

**Client:** pure-Dart `XpEngine` in `lib/domain/progression/` mirrors
`xp_rules` for optimistic UI; `user_progress` is streamed like
`pro_entitlements` (`serverProProvider` pattern) and wins on mismatch.

**Streaks:** `StreakEngine` computes from `habit_logs` dates. The stored
`habits.streak_label` string stays display-only and is never an input.

## 3. Reward Points (RP) — Phase 4, 8, 9

```
rp_rules            (rule_id pk, kind text  -- 'streak_7'|'streak_30'|'streak_90'|
                     'goal_major'|'sponsored', points int, params jsonb,
                     campaign_id null, per_user_limit int, active bool)
                     seed: streak_7 = 100, streak_30 = 300, streak_90 = 750
rp_ledger           (id identity pk, user_id, delta int  -- +earn / -spend,
                     reason text, rule_id null, redemption_id null,
                     idempotency_key text, created_at,
                     unique (user_id, idempotency_key))
rp_balance          VIEW: user_id, sum(delta)   (never negative: enforced in RPCs)
rp_claims           (user_id, rule_id, source_key, status, evidence jsonb,
                     reviewed_by null, created_at, unique (user_id, rule_id, source_key))
merchants           (id, name, regions text[], contact, active)
offer_categories    (id, name_key, goal_category)          -- offers ↔ user goals
offers              (id, merchant_id, category_id, title, discount_type
                     ('percent'|'fixed'), discount_value, rp_cost, regions text[],
                     eligibility jsonb, valid_from, valid_to, inventory int, active)
campaigns           (id, sponsor merchant_id, kind, starts_at, ends_at, budget_rp,
                     rules jsonb)
voucher_codes       (id, offer_id, code_ciphertext bytea, status
                     ('available'|'issued'|'expired'), issued_to null, issued_at null)
redemptions         (id, user_id, offer_id, voucher_id, rp_cost, status
                     ('issued'|'refunded'|'expired'), idempotency_key,
                     created_at, unique (user_id, idempotency_key))
affiliate_clicks    (id, user_id, offer_id, click_token, created_at)
user_consents       (user_id, purpose, version, granted bool, at)
audit_log           (id, actor, action, target, details jsonb, at)
fraud_signals       (user_id, signal, score, details jsonb, at)
```

**RPCs (SECURITY DEFINER, one transaction each, clients have no table writes):**
- `claim_milestone_rp(rule_id)` — recomputes eligibility from `sync_items`
  server-side (consecutive `habit_logs` with `deleted=false`, each counted only
  if `first_seen_at::date - log_date <= 1`), checks account age, caps, fraud
  score; inserts `rp_claims` + `rp_ledger` with key `<rule>:<period>`.
- `redeem_offer(offer_id, idempotency_key)` — lock balance
  (`pg_advisory_xact_lock(user)`), check region/eligibility/expiry/limits,
  `SELECT … FROM voucher_codes WHERE offer_id=… AND status='available'
  FOR UPDATE SKIP LOCKED LIMIT 1`, debit ledger, write `redemptions`,
  `audit_log`; returns the decrypted code once.
- `refund_redemption(id)` / scheduled `expire_redemptions()` — admin/cron only,
  reverse via a compensating `+delta` row (ledger is never edited).

**Voucher secrecy:** codes encrypted at rest (Supabase Vault key), decrypted
only inside `redeem_offer`. **Merchants never see** tasks, goals, calendar,
notes or health data — only `redemption id, offer id, timestamp` and, with
consent in `user_consents`, region.

## 4. Anti-fraud baseline (before any RP goes live)

- Server-clock eligibility (`first_seen_at`), no backfilled check-ins.
- Account age ≥ N days; one claim per rule per period (unique keys).
- Per-user monthly RP cap; per-offer per-user redemption limit.
- Device attestation (App Attest / Play Integrity) on claim + redeem.
- Velocity rules → `fraud_signals`; manual review above threshold.
- Self-reported habits are inherently unverifiable: keep RP value low, or
  require verified sources (HealthKit / Health Connect, eligibility boolean
  only, never shared) for fitness challenges — **product decision pending.**

## 5. Open decisions (product owner)

1. Self-reported vs verified completion for RP (and monthly cap value).
2. Launch regions for the marketplace (drives `regions`, consent, tax).
3. Admin back-office: separate web app vs Supabase dashboard for MVP.
4. Level curve `f(total_xp)` and initial `xp_rules` values (Phase 2).
