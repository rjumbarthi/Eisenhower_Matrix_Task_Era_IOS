# Screen Inventory — 2026-12-10

Branch `phase1/foundation` @ `1289cba`. Routes are in `lib/routing/routes.dart` and `lib/routing/app_router.dart`.
Labels: **[V]** verified · **[I]** inference · **[R]** recommendation · **[U]** unknown.

## 1. Existing screens to preserve (no redesign)

| Area | Files (`lib/screens/…`) |
|---|---|
| Focus tab | `focus/focus_screen.dart` (Level strip + Daily quests card), `pomodoro_screen.dart`, `focus_session_modal.dart`, `focus_list_screen.dart`, `brain_dump_screen.dart`, `eod_reflect_screen.dart`, `weekly_review_screen.dart`, `predictive_ai_screen.dart` |
| Goals | `focus/goals_screen.dart`, `goal_detail_screen.dart`, `edit_goal_screen.dart` |
| Tasks | `tasks/*` |
| Habits | `habits/habits_screen.dart`, `habit_detail_screen.dart`, `habit_stats_screen.dart`, `add_habit_screen.dart`, `add_slot_screen.dart` |
| Calendar, Notes, Inbox, Databases, Search | `calendar/`, `notes/`, `inbox/`, `databases/`, `search_screen.dart` |
| Profile / Settings / Paywall / Legal | `profile/profile_screen.dart`, `edit_profile_screen.dart`, `referral_screen.dart`, `settings/*`, `paywall_screen.dart`, `legal_screen.dart` |
| Onboarding | `onboarding/*` (language → quote → sign-in/up → 6-step onboard) |

**[V]** The bottom nav is `lib/widgets/kaal_bottom_nav.dart`. It does not change.

## 2. The nine requested MVP screens mapped to what exists

| # | Requested | Status | Where |
|---|---|---|---|
| 1 | Daily Quests | **Exists** **[V]** | `focus/daily_quests_screen.dart`, entered from the Focus card |
| 2 | Life Progress | **Exists** **[V]** | `focus/progress_screen.dart`, route `/focus/progress`, entered from the Focus Level strip and the Profile card |
| 3 | Skill Tree | **Covered by section** **[V]** | SKILLS section of Life Progress (`widgets/skill_row.dart`). A separate screen is v1.1 **[R]** |
| 4 | Achievements | **Exists** **[V]** | `habits/achievements_screen.dart`, linked from Life Progress. No unlock dates (not persisted) |
| 5 | Rewards Store | **Exists** **[V]** | `profile/rewards_screen.dart`, route `/profile/rewards` (shown only when signed in and the `rewards` flag is on) |
| 6 | Reward Details | **Exists as sheet** **[V]** | `_RedeemSheet` in `rewards_screen.dart` |
| 7 | Wallet & History | **Partial** **[V]** | Balance in the header. **No RP ledger list.** Add an "RP HISTORY" section to the Rewards screen, with no new route **[R]** |
| 8 | Redemption | **Exists as sheet** **[V]** | `_RedeemSheet` calls `redeem_offer` and shows the code with a Copy button |
| 9 | My Active Rewards | **Exists as section** **[V]** | "YOUR CODES" in `rewards_screen.dart`. Needs expiry and instructions once those schema fields exist **[R]** |

## 3. Combined screens (recommended final shape)

- **[R]** **Life Progress** = Progress + Skills + RP milestones + Achievements link + Frames. This is one route and is already built.
- **[R]** **Rewards** = Store + Details/Redeem sheet + YOUR CODES + **RP HISTORY (new section)**. This is one route.
- Result: the 9 requested screens become **3 routes** (Quests, Progress, Rewards) plus the existing Achievements route. Only one new UI section is needed.

## 4. Dialogs, sheets and notifications

| Element | Status |
|---|---|
| Redeem confirm / result sheet | Exists (`_RedeemSheet`) **[V]** |
| Quest detail pane | Exists (`questPaneProvider`, DualPane right side) **[V]** |
| Level-up / RP-earned celebration | `widgets/reward_modal.dart` exists. Whether it is wired up is **[U]**. Recommended: a small toast on RP award, reusing `reward_modal` **[R]** |
| Push notification "RP earned" | Missing. v1.1 **[R]** |

## 5. Onboarding and account screens needed for rewards

- **[V]** Rewards require sign-in, because RP is server-only. The sign-in and sign-up screens already exist.
- **[R]** Add one **Rewards terms acknowledgement** (checkbox inside the redeem sheet on first redemption) once legal terms exist. No new onboarding step is needed.
- **[R]** Delete-account flow (existing `delete-account` function) must also delete `rp_ledger` and `redemptions`. Those tables cascade on `auth.users` delete **[V]** (`014_rewards_marketplace.sql` `on delete cascade`).

## 6. Future v1.1 / v2 screens (do not build in the MVP)

- Weekly / monthly challenges (section on the Daily Quests screen).
- Standalone Skill Tree.
- Achievement history with dates.
- Sponsored challenge detail.
- Avatar customization beyond level frames.

## 7. Internal and admin interfaces (not in the consumer app)

| Need | MVP answer |
|---|---|
| Add merchants, offers, voucher codes | Supabase dashboard / SQL, done by the owner **[R]** |
| Flip `app_flags.rewards` | Supabase dashboard **[V]** |
| Review redemptions and fraud | SQL on `redemptions`, `rp_ledger`, `offer_clicks` **[R]** |
| Merchant self-service portal | v2, separate web app, never inside the mobile app **[R]** |

---

## Revision B (2026-12-10): screens for habit rewards, products, community

The 12 requested screens map onto **2 new routes + sections/sheets on existing screens**:

| Requested | Recommendation | Where |
|---|---|---|
| Habit details & reward eligibility | **Section** "Rewards" on the existing habit detail: category, XP per check-in, whether it counts toward a challenge and why | `habits/habit_detail_screen.dart` |
| Habit category picker | **Field** on add/edit habit | `habits/add_habit_screen.dart` |
| Habit challenge details + weekly challenge progress | **Section** "This week" on Daily Quests (fitness x/5, tasks x/5, 30-day x/12) with a detail pane via the existing `DualPane` | `focus/daily_quests_screen.dart` |
| Reward earning explanation | **Sheet** opened from any RP HISTORY row | `profile/rewards_screen.dart` |
| Rewards marketplace | **Existing** Rewards screen + category filter chips + "For your habits" row | `profile/rewards_screen.dart` |
| Product details + redemption confirmation | **Existing** redeem sheet, extended with image, offer-type label, prices, terms, disclosure, region, expiry | `_RedeemSheet` |
| My Active Rewards | **Existing** YOUR CODES + status + expiry | `rewards_screen.dart` |
| Reward transaction ledger | **Built** (RP HISTORY, uncommitted) | `rewards_screen.dart` |
| Community activity feed | **New route** `/profile/community` | new `profile/community_screen.dart` |
| Community claim details | **Sheet** on the feed | same file |
| Reward transparency & rules | **New route** `/profile/rewards/how` | new `profile/rewards_rules_screen.dart` |
| Share to community | **Button** on the redeem result sheet + challenge-complete toast | — |
| Pseudonym setting | **Row** in edit profile | `profile/edit_profile_screen.dart` |

Navigation: the bottom nav is unchanged. Community and Rules are reached from the Rewards header (two icon buttons), and Rules is also reachable from ledger rows.
