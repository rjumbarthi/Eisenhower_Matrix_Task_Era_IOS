# App blocker: design

Date: 2026-12-23. Status: awaiting review.

## Goal

Let a user limit distracting apps from Settings → App blocker, on Android and iPhone.

## Stages

1. **Stage 1 (this spec):** block native apps by schedule, daily time limit and Focus lock. Sleep presets, Post Mode, and a reel limit on Android.
2. **Stage 2 (separate spec):** web versions of the social apps inside Kaal, with reel limits and hiding of ads and suggested posts.

Not in either stage yet: earning minutes from tasks or coins, weekly review charts, syncing rules between devices, Windows, macOS.

Ad blocking inside native apps is excluded. Google Play's Device and Network Abuse policy bans blocking another app's ads.

## Screen

Settings → App blocker. Built from Kaal's own widgets and theme tokens. Hidden on Windows, macOS, Linux, web and iOS below 16. No prototype PNG exists for it.

1. **Setup:** each permission, why it is needed, and a button to grant it. On Android this is the in-app disclosure with affirmative consent, shown before opening Accessibility settings.
2. **Rules:** list, add, edit, delete, on/off.
3. **Focus lock:** one switch and its own list of apps.
4. **Today:** blocks resisted and overrides used. Android also shows time used and reels watched.

## Rules

A rule has a name, a set of apps, an on/off switch, strict mode, and at least one of:

| Limit | Meaning |
|---|---|
| Schedule | Chosen weekdays, start and end time. An end earlier than the start runs past midnight and belongs to the start day. Minimum length 15 minutes (Apple's minimum). |
| Daily time limit | Minutes of use per day, shared by the rule's apps. |
| Reel limit (Android) | 0 (block reels) or 100 to 1000 per day, shared by the rule's apps. |

- An app is blocked if **any** enabled rule or the Focus lock blocks it.
- A reel limit blocks only the Reels or Shorts screen, not the whole app.
- Counters reset at local midnight.
- At most 10 rules, because Apple caps concurrent schedules.

## Sleep presets

Templates that prefill a schedule rule for every day. The user picks the apps and can change the times.

| Preset | Default time |
|---|---|
| Wind-down | 21:30 to 22:30 |
| Overnight | 22:30 to 06:30 |
| Morning | 06:30 to 07:30 |

Each one is an ordinary rule, so it counts toward the rule limits (free users can have one).

## Post Mode

Unlocks one blocked app for 5, 10, 15 or 30 minutes, then locks it again. Started from the App blocker screen, after the same 30-second wait as the block screen. Free.

- Not available for strict rules or during Focus lock.
- Does not lift reel limits, so the user can post without opening the reel feed.
- iPhone: the minutes are minutes of use.

## When something is blocked

- Android: full-screen block with the rule name, the user's top task, **Close** and **5 more minutes**. The second button enables after 30 seconds.
- iPhone: Apple's shield with the rule name, top task and the same two buttons. There is no countdown. "5 more minutes" means 5 minutes of use.
- **Strict mode:** no override. While the rule is blocking, it cannot be edited, disabled or deleted. Kaal never stops the user from revoking permissions or uninstalling.

## Focus lock

- On while a Pomodoro or a focus session is running. Off on pause, reset, end and breaks.
- Dart passes the **end time** to native code, so the lock lifts even if Kaal is killed.
- A Pomodoro paused from its notification must also lift the lock. Android reads the persisted pause state. On iPhone, if native code cannot see the pause, the lock lifts when Kaal next opens; the implementation plan must confirm which applies.
- iPhone: a session under 15 minutes that outlives Kaal may stay locked until the 15-minute minimum.

## Free and Pro (`isProProvider`)

- Free: one rule and Focus lock.
- Pro: up to 10 rules, strict mode, reel limit.
- If Pro lapses, the oldest rule keeps working and the others are switched off, not deleted. Strict mode and reel limits stop applying.

## Architecture

**Shared Dart, `lib/blocker/`:** rule model, storage in `shared_preferences`, Riverpod provider, screen, Pro limits, and the `taskera/blocker` method channel. Rules stay on the device and are not synced.

Channel calls: permission status, request a permission, pick apps, apply rules and Focus lock, read today's figures.

**Android (Kotlin):**
- `AccessibilityService` watches the foreground app, counts usage, and draws the block screen as an accessibility overlay.
- Reels and Shorts are detected by screen identifiers, and swipes on those screens are counted. Supported apps at launch: Instagram, YouTube and TikTok, each shipped only once detection is verified on a device. TikTok's limit applies to its video feed, leaving messages and posting usable.
- The block-or-allow decision is one pure function of rules, app, time and today's usage.
- App list comes from a launcher-intent query. Do not request `QUERY_ALL_PACKAGES`.

**iPhone (Swift):**
- `FamilyControls` individual authorization and app picker. Picked apps are opaque tokens, so Dart stores only an identifier for each selection.
- `ManagedSettings` applies shields.
- Three extensions: DeviceActivity monitor, shield configuration, shield action. They share data through the existing app group.

## Failure handling

- A permission is off: the screen shows "Blocking is off" with a button to fix it.
- Reel detection does not recognize a screen: the app is allowed. A detection failure never locks the user out.
- Kaal, the dialer, system Settings and the launcher can never be blocked.
- Stored rules that cannot be read: nothing is blocked and the screen says rules need to be set up again.

## Testing

- Dart unit tests: rule storage round trip, Pro limits and lapse, Sleep presets, Post Mode eligibility.
- Kotlin unit tests: the decision function, including midnight crossover, shared limits, overrides and Post Mode expiry.
- Device checklist on real Android and iPhone: each limit type, override, Post Mode, strict mode, Focus lock with Kaal killed, permission revoked, reboot.

## Release requirements

- **Apple:** request the Family Controls (Distribution) entitlement for `com.port443.kaal`. TestFlight builds need it, and iPhone work cannot be tested from Windows without it.
- Each new iOS extension needs the entitlement, an App ID and a provisioning profile in the iOS build workflow.
- **Play:** AccessibilityService declaration, demo video, in-app disclosure, updated data safety form and privacy policy.
- Android ships first. iPhone ships separately.

## Risks

- Play or Apple may reject the feature. Ship it behind a feature flag so the rest of the app can still release.
- Instagram, YouTube and TikTok updates can break reel detection.
