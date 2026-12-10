# Reward Economics & Offer Pricing — 2026-12-10

Labels: **[V]** verified in repo · **[A]** product assumption (from the brief, not validated) · **[R]** recommendation · **[U]** unknown.
No real prices, merchants, inventory or redemption rates are known. Every number below is either from the brief **[A]** or a formula variable.

## 1. What exists vs what the brief proposes

| | Live in schema today **[V]** | Brief proposes **[A]** |
|---|---|---|
| Habit XP | flat 10 per check-in, cap 150/day (`011_xp_engine.sql:42`) | per category: walk 8, run 10, gym 10, read 5, study 8, meditate 4 |
| Task XP | by quadrant: Q2 15, Q1 10, Q0/Q3 5, Q4 2, cap 200/day (`011:37-41`) | meaningful priority task 5 |
| Goal XP | goal complete 100 (`011:44`) | major milestone 20 |
| RP | streak 7/30/90 days = 100/300/750 (`012:33-35`) | weekly fitness 10/15/20, weekly tasks 5/10, monthly 12 active days = 40 |

**[R]** Adopt the brief's RP challenges and **retire the streak rules** (`rp_rules.active = false`; the ledger keeps past awards). The two scales differ by ~10×, so running both would make the challenge rewards meaningless. XP changes are optional; the current values work, and changing them shifts every user's level (decision E1).

## 2. RP issuance ceiling per user (from the brief's schedule) [A]

| Source | Max per period | Max ≈ per 30 days |
|---|---|---|
| Weekly fitness (highest tier only) | 20 / week | 86 |
| Weekly tasks (highest tier only) | 10 / week | 43 |
| Monthly active-days challenge | 40 / 30 days | 40 |
| **Total ceiling** | | **≈ 169 RP / month** |

The ceiling is a hard upper bound set by caps. It does not depend on how hard anyone exercises. Typical earning **[U]** is lower and must be measured during the pilot.

## 3. Offer pricing model [R]

RP price is derived from funded value. It is never chosen arbitrarily:

```
V   = value of 1 RP in currency, fixed per region by the owner
      (e.g. derived from: monthly reward budget per active user ÷ expected RP earned per active user)
rp_cost(offer) = ceil( user_benefit(offer) / V )
user_benefit   = discount value (discount offers)
               | retail price − user payment (funded product claims)
               | 0 → minimum rp_cost floor (affiliate offers: RP only gates access)
```

Funding check per offer (must hold before an offer goes live):

```
TaskEra cost per redemption = user_benefit − merchant_funded − sponsor_funded − affiliate_commission
expected cost = cost per redemption × expected redemptions (inventory cap)
expected cost ≤ campaign budget   (else: lower inventory, or reject the offer)
```

- Merchant-funded discount codes and affiliate offers have **zero** TaskEra cost. They are the MVP default **[R]**.
- Partner-funded product claims are allowed only with a signed funding amount, an inventory count and merchant-side fulfilment **[R]**.
- RP liability: unspent RP is **not** a financial liability as long as RP has no cash value and offers are funded per campaign. Inventory caps bound the exposure **[I]** (to be confirmed by legal, decision E6).

## 4. Pilot metrics to collect before final pricing [R]

RP earned per active user/week; redemption rate per offer; % of RP never spent; claim → merchant conversion (affiliate postbacks); retention of users who complete ≥1 challenge vs those who don't. The analytics events to add are listed in `../roadmap/implementation-roadmap.md` (E-steps).

## 5. Fraud economics

Caps bound the maximum farmable RP to about 169 per account per month. Multi-account farming is the main economic risk. Defences are listed in `../security/rewards-threat-model.md` (T4, T18–T24). An offer is worth attacking only if the value of 1 RP across many accounts exceeds the cost of faking those accounts. Keep `V` low and inventory capped until attestation ships.
