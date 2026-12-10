# Community Feed & Reward Transparency — 2026-12-10

Labels: **[V]** verified · **[A]** assumption · **[R]** recommendation · **[U]** unknown.
**[V]** Neither feature exists today. There are no community tables, routes or screens. The RP ledger exists (`012`) and is shown in the app as RP HISTORY (uncommitted work on `rewards_screen.dart`).

## 1. Community feed design [R]

### Content comes only from real records
- A post can be created **only** through a server function `share_claim(redemption_id)` or `share_challenge(ledger_id)`. The server writes the post from the actual `redemptions` / `rp_ledger` row: challenge name, RP spent, offer type, merchant/sponsor disclosure, date and status.
- **No free text in the MVP.** Users cannot type captions, so there's nothing to moderate and no way to fabricate a testimonial. The only user-chosen text is the pseudonym.
- Clients have no INSERT grant on posts. The feed is read through a view that exposes only safe columns.

### Fields shown
Pseudonym (default: generated, e.g. "Runner-4821"), achievement/challenge, reward, RP spent, date, offer type label, "Sponsored by X" / "Affiliate link" disclosure, claim status.

### Never shown
Task or goal text, calendar, notes, habit names typed by the user (only the **category** such as "Walking"), health data, location, email, real name unless the user explicitly chooses it.

### Privacy controls
- Opt-in per post (a "Share to community" button on the result sheet), off by default; there is no global auto-share.
- The user can hide a post at any time: it's soft-hidden immediately and hard-deleted when the account is deleted (cascade).
- A pseudonym is set once in Profile and can be changed.
- Merchants see nothing. The feed is visible only to signed-in TaskEra users in the MVP **[R]**. A public web feed is v2.

### Claim states (shown honestly)
`unlocked` (RP spent, code issued) → `claimed` (affiliate click logged / code copied) → `delivered` / `redeemed` **only if the merchant confirms it** (postback or merchant report). Without confirmation, the post shows "Code issued", never "Delivered".

### App Store 1.2 (user-generated content) [I]
Pseudonyms are user-generated. The MVP needs a profanity filter on pseudonyms, a "Report" action on posts and the ability to block a pseudonym. Approval is not guaranteed.

## 2. Reward Transparency Center [R]

One screen, **"How rewards work"**, reached from the Rewards header and from every ledger row:
1. **XP rules:** rendered live from `xp_rules` (already readable by clients, `011:72`).
2. **RP rules:** rendered from `rp_rules` (readable, `012:62`): challenge requirements, tiers, "highest tier only", caps.
3. **Spending:** offer types explained; "RP is never cash, never transferable".
4. **Funding:** for each live offer, who funds it (merchant / sponsor / affiliate / TaskEra).
5. **Expiry & redemption conditions:** from the offer terms fields.
6. **Self-reported vs verified:** "All activity is self-reported. No verified badge is shown" (until health integration exists).
7. **Disputes & corrections:** via the existing support chat (`support-message` function). Corrections are posted as new ledger rows with reason `correction` by an audited admin function. Rows are never edited.

**Ledger rows explain themselves:** each award stores `details` jsonb (challenge, week, sessions counted, tier). A row tap opens a sheet such as "Weekly fitness challenge, week of 1 Dec: 4 qualifying sessions → tier 15 RP".
