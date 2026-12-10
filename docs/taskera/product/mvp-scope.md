# TaskEra MVP Scope — 2026-12-10

Branch audited: `phase1/foundation` @ `1289cba` (1.0.9+57, on TestFlight).
Labels: **[V]** verified in repo · **[I]** inference · **[R]** recommendation · **[U]** unknown.

## Positioning

"Level Up Your Life. Plan. Execute. Progress." TaskEra is first a personal execution app. Progression and rewards are layered on top of real activity. They never replace it.

## The four systems: built vs missing

### A. Personal Execution Engine: **built**
| Feature | Evidence |
|---|---|
| Tasks, 2×2 matrix | `lib/screens/tasks/` **[V]** |
| Goals | `lib/screens/focus/goals_screen.dart`, `goal_detail_screen.dart` **[V]** |
| Habits + streaks | `lib/screens/habits/` **[V]** |
| Calendar | `lib/screens/calendar/` **[V]** |
| Focus / Pomodoro | `lib/screens/focus/pomodoro_screen.dart`, `focus_session_modal.dart` **[V]** |
| Brain Dump | `lib/screens/focus/brain_dump_screen.dart` **[V]** |
| Daily planning / reflection | `eod_reflect_screen.dart`, `weekly_review_screen.dart` **[V]** |
| Recurring tasks | Label only. There is no recurrence engine (Phase 0 audit). **[V]** Out of MVP scope **[R]** |
| Cloud sync | `supabase/migrations/008_sync_items.sql` (`sync_push`, per-user keys, tombstones) **[V]** |

### B. Life Progression Engine: **built, two gaps**
| Feature | Status |
|---|---|
| XP (server-authoritative) | `011_xp_engine.sql`: trigger on `sync_items`, append-only `xp_ledger` **[V]** |
| XP while signed out | `lib/domain/progression/local_xp.dart` (mirrors the server rules) **[V]** |
| Levels | `xpForLevel(L) = 50·(L−1)·L`, `lib/data/providers/xp_provider.dart` **[V]** |
| Skills (5) | `013_skill_xp_view.sql`, `lib/widgets/skill_row.dart` **[V]** |
| Daily quests | `lib/domain/quests/daily_quests.dart`: 4 kinds (Q2 task, habit, focus, goal task). Quests show the XP their action already earns; they pay no extra XP **[V]** |
| Weekly / monthly challenges | **Missing** **[V]**. Recommended for v1.1 **[R]** |
| Achievements | `lib/screens/habits/achievements_screen.dart`, derived on the fly. **Not persisted**, so there are no unlock dates **[V]** |
| Avatar frames | `avatarFrameForLevel` at levels 5/10/20/30 **[V]** |

### C. Reward Eligibility Engine: **built**
| Feature | Evidence |
|---|---|
| RP, separate from XP | `012_rp_streak_milestones.sql` has its own rules, ledger and balance. No XP→RP path exists **[V]** |
| Verified milestones | 7/30/90-day habit streaks = 100/300/750 RP, awarded by a server trigger **[V]** |
| Duplicate prevention | `rp_ledger unique (user_id, idempotency_key)`. One award per rule per window across all habits **[V]** |
| Anti-backfill | A day counts only if it synced between 1 h before and 2 days after that day (server clock) **[V]** |
| RP expiry | **None** **[V]**. Decision needed (see `risks/open-decisions.md`) |

### D. Discount Rewards Marketplace: **built, shipped dark**
| Feature | Evidence |
|---|---|
| Merchants, offers, voucher pool, redemptions | `014_rewards_marketplace.sql` **[V]** |
| Atomic redemption | `redeem_offer()` SECURITY DEFINER, row locks, `SKIP LOCKED` voucher **[V]** |
| Affiliate offers | `015_affiliate_clicks.sql`, `open_affiliate_offer()` **[V]** |
| Consumer UI | `lib/screens/profile/rewards_screen.dart` (store + redeem sheet + "YOUR CODES") **[V]** |
| Live status | `app_flags.rewards = false`. **No merchants or offers exist** **[V]** |
| Offer categories, terms, instructions, voucher expiry | **Missing** in the schema **[V]** |
| RP history (wallet) view | **Missing** in the UI. The ledger exists server-side **[V]** |

## What the MVP is

**[R]** The MVP is A + B + C as already built, plus D switched on. Before switching D on, the MVP needs:
1. An RP history section on the Rewards screen.
2. Additive offer and voucher fields (category, terms, instructions, `expires_at`).
3. The security controls from `security/rewards-threat-model.md` that are marked "before flag-on".
4. At least one signed merchant with real codes, plus legal RP terms.

Without real merchants, D stays dark. The app is still a complete product (A + B + C) and does not promise rewards it can't deliver.

## Explicit non-goals (MVP and later)

- No cash, cash-equivalents, withdrawal, transfer or sale of RP.
- No purchased inventory or shipping.
- No conversion from XP to RP.
- No merchant ever receives tasks, goals, calendar, notes or health data.
- No invented offers, discount percentages or partnerships. Offers are loaded only from signed agreements.

## Deferred to v1.1 / v2

| Item | Target | Reason |
|---|---|---|
| Weekly / monthly challenges | v1.1 | Daily quests prove the loop first |
| Separate Skill Tree screen | v1.1 | The 5-skill list on Life Progress already covers the MVP need |
| Persisted achievements with dates | v1.1 | Needs a new table and backfill rules |
| Affiliate postback receiver | v1.1 | Depends on which network is chosen |
| Sponsored challenges | v2 | Needs sponsor contracts and sweepstakes and legal review |
| Merchant admin web app | v2 | The Supabase dashboard is enough for 1–3 pilot merchants **[R]** |
| Recurrence engine | v1.1 | Execution feature, independent of rewards |
| Device attestation (App Attest / Play Integrity) | Before scale | See the threat model |

---

## Revision B (2026-12-10): habit rewards, product marketplace, community

Supersedes parts of the scope above where they conflict. Labels as above; **[A]** = brief assumption, not validated.

### Revised MVP
1. **Execution engine:** unchanged (built).
2. **Progression:** XP by **habit category** (configurable `habit_categories` + `xp_rules`); priority-task and goal-milestone XP. Levels, skills and frames are unchanged.
3. **Reward eligibility:** **weekly fitness, weekly priority-task and 30-day active-days challenges** replace streak milestones (decision E2). One unit per challenge per day, highest tier only, caps, no retroactive awards, every award explained in the ledger.
4. **Marketplace:** five labelled offer types (discount, affiliate, sponsored, funded claim, user-paid); product listing fields; category filters; habit-based "For your habits" row. **TaskEra never ships products or collects addresses** **[R]**.
5. **Transparency:** "How rewards work" screen + self-explaining ledger rows (RP HISTORY is built; explanations are new).
6. **Community:** opt-in, pseudonymous feed of **server-generated** posts from real claims and challenges. No free text in the MVP.

### Habit & task reward matrix [A values, R structure]

| Category group | Categories | XP per qualifying check-in [A] | Qualifies for RP challenge | Min planned minutes [A] |
|---|---|---|---|---|
| Fitness | walk | 8 | fitness | 30 |
| | run / jog | 10 | fitness | 20 |
| | gym / strength | 10 | fitness | — |
| | cycle, yoga, stretch | proposed 8 / 6 / 4 **[R, needs approval]** | fitness (stretch: no) | 20 / 20 / — |
| Learning | read | 5 | no (XP only) | 20 |
| | study, skill, language, prof. dev | 8 | no | 30 |
| Wellbeing | meditate | 4 | no | 10 |
| | journal, sleep routine, routine | 4 **[R]** | no | — |
| Productivity | morning / weekly planning, deep work | 5 **[R]** | no | — |
| Tasks | meaningful priority task (server-derived) | 5 | tasks | — |
| Goals | major milestone | 20 | no | — |
| Any | active day (≥1 qualifying unit) | — | 30-day challenge | — |

**[R]** In the MVP only fitness and priority tasks earn RP. Learning and wellbeing stay XP-only until there's a way to tell self-reported reading or meditating from tapping a button. Every row is a config row, so this can change without an app release.

### Deferred (added)
- Health/device verification and the "verified" badge: v2.
- Public web community feed and free-text posts: v2.
- Partner-funded product claims **with TaskEra-run fulfilment**: never in the MVP. Claims are fulfilled by the merchant only.
