# Open Decisions — 2026-12-10

Each decision needs Rajesh's approval. **[R]** = my recommendation.

| ID | Decision | Options | Recommendation | Blocks |
|---|---|---|---|---|
| D1 | Should RP expire? | Never / 12 months unused / 6 months | **[R]** Never during the MVP. Revisit once offers are live | R2 terms text |
| D2 | Launch regions for the marketplace | India first / US / EU / global | **[U]** Depends on merchant supply. Regions drive legal rules (DPDP, GDPR, US gift-card and sweepstakes law) | R4 |
| D3 | Merchant pipeline | Which pilot merchants or affiliate networks are committed? | **[U]** No flag-on without ≥1 signed agreement | R5, R6 |
| D4 | Admin tool | Supabase dashboard / separate web admin | **[R]** Dashboard for ≤3 merchants; web admin in v2 | — |
| D5 | Legal RP terms and counsel | Who drafts them, and when | **[U]** Required before flag-on | R4 |
| D6 | Encryption of voucher codes | Disk encryption only / Supabase Vault column | **[R]** Vault if any single offer is worth more than a small amount | R3 |
| D7 | Device attestation | Before flag-on / before scale | **[R]** Before scale (marketing push), not before internal flag-on | R9 |
| D8 | Weekly/monthly challenges | MVP / v1.1 | **[R]** v1.1 | R8 |
| D9 | Skill Tree | Section (current) / separate screen | **[R]** Keep the section for the MVP | R8 |
| D10 | RP sizing (`rp_cost` per offer) | Experimental values | **[R]** About one 30-day streak (300 RP) per mid-tier offer. Needs approval per offer | R5 |
| D11 | "iPhone Duo" | Which device? (Surface Duo, Android foldables, other) | **[U]** Needs clarification. iPad is enabled (`TARGETED_DEVICE_FAMILY = "1,2"`) | R10 |
| D12 | `android/main` remote | Merge / force-update from main / leave | **[U]** Its history has diverged; it lacks phases 1–11 | Android release |
| D13 | Staging Supabase | Create a branch or project / keep applying to production | **[R]** Create staging before migration 016 | R2 |
| D14 | Affiliate network | Impact / CJ / regional / none for the MVP | **[U]** Check each network's ToS for incentivised-traffic rules | R7 |

## App Store notes [I]

- **3.1.1:** RP must never unlock Pro or any in-app digital content. The current schema has no such path **[V]**.
- **4.3 (spam):** Keep one app identity (`com.port443.kaal`). The execution + quests + progression loop is real functionality. No feature guarantees approval.
- **5.1.1:** No health or user content is shared with merchants **[V]**.
- Rewards are hidden while the flag is off, so review won't see empty marketplace screens **[V]**.

---

## Revision B decisions (2026-12-10)

| ID | Decision | Recommendation |
|---|---|---|
| E1 | Change existing XP values to the brief's per-category schedule? | **[R]** Keep current task-quadrant XP; add per-category habit XP only. Changing task XP shifts everyone's level |
| E2 | Retire 7/30/90 streak RP (100/300/750) in favour of weekly/monthly challenges? | **[R]** Yes; the scales are incompatible. Already-awarded RP stays |
| E3 | Which categories earn RP? | **[R]** Fitness + priority tasks only in the MVP |
| E4 | Values for categories the brief didn't price (cycle, yoga, stretch, journal, planning…) | Needs owner values. Proposals in mvp-scope are placeholders |
| E5 | `V` (value of 1 RP) per region and the monthly reward budget | **[U]** Owner + finance |
| E6 | Unspent RP as a liability (accounting/legal) | **[U]** Legal |
| E7 | Funded product claims in the MVP? | **[R]** Only with merchant-side fulfilment and signed funding; TaskEra handles no addresses |
| E8 | Community in the MVP or v1.1? | **[R]** v1.1 after the marketplace has real claims; an empty feed or one with only staff activity would look fake |
| E9 | Pseudonym default and real-name option | **[R]** Generated pseudonym default; real name never offered in the MVP |
| E10 | Who reviews merchant images/terms before publishing | **[U]** Owner (admin process) |
| E11 | Meaningful-task definition (Q2 or P1/P2, ≥1 h old, ≤2/day) | Needs approval |
| E12 | Rest-day policy | **[R]** Implicit: weekly counts, not streaks; the max tier (5) leaves 2 rest days |

## Status — 2026-12-10

All D1–D14 and E1–E12 recommendations **approved by the owner** ("go ahead for all approvals"), including the B0 gate.
D13 note: 016/017 were rehearsed inside a rolled-back transaction on production (fake user, no residue verified) instead of a paid staging branch. A real staging branch still needs cost approval.
