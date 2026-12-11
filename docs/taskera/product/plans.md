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

## Known limits
- Android cannot switch Basic → Pro in place (no replace flow built); the guard keeps Pro safe but the user may pay for both until they cancel Basic in Play.
- Ads/consent code cannot be exercised by unit tests; verify on a real device (Free account) before release.
- Basic/Pro product pricing in the paywall comes from the store, never hardcoded.
