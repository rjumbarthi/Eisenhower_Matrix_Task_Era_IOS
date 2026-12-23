# App blocker (Android) Implementation Plan

> **For agentic workers:** use superpowers:executing-plans. Lean plan: files, interfaces and tests; code is written in the task.

**Goal:** Stage 1 of the app blocker on Android.

**Architecture:** Flutter owns rules and UI and hands native code one JSON config. A Kotlin accessibility service enforces it with a pure decision function.

**Spec:** `docs/superpowers/specs/2026-12-23-app-blocker-design.md`. iPhone gets its own plan.

## Global Constraints

- minSdk 28. No new Flutter packages. Never `QUERY_ALL_PACKAGES`.
- Kaal widgets and theme tokens only. No Material `Switch`, `Card`, `ListTile`, `AppBar`.
- Free: one rule + Focus lock + Post Mode. Pro: 10 rules, strict mode, reel limit. Lapse: oldest rule only.
- Reel limit 0 or 100–1000. Schedule at least 15 minutes. Post Mode 5/10/15/30. Override 5 minutes after 30 seconds.
- Kaal, dialer, system Settings and launcher are never blocked. Unreadable config blocks nothing.
- Commit on `main`. Do not push.

## Decisions made while planning

- Pomodoro lock is read by Kotlin from Flutter's `FlutterSharedPreferences` (`flutter.kaal.pomodoro.*`), so pause from a notification works with no sync. Only the focus-session popup pushes `focusUntilMs`.
- The accessibility service is declared in `android/app/src/debug/AndroidManifest.xml` only. A release build has no service and hides the screen, so Play releases are not held up before the declaration is filed. Move the block to `src/main` to ship.
- Reel detection ids are unverified. Release builds offer reel limits only for packages in `verifiedReelPackages` (empty at first); debug builds offer all three.
- Visibility: `kDebugMode || app_flags.app_blocker`, and Android, and the service is declared.

### Task 1: Rules model (Dart, TDD)

**Files:** `lib/blocker/block_rule.dart`, `test/blocker_rule_test.dart`

**Produces:** `BlockRule` (`id, name, apps, enabled, strict, days, startMin, endMin, dailyMinutes, reelLimit, createdAt`; `toJson`, `fromJson`, `String? error`), `decodeRules(String?) -> List<BlockRule>?` (null = unreadable), `encodeRules`, `effectiveRules(rules, isPro)`, `canAddRule(rules, isPro)`, `sleepPresets`, `postModeAllowed(rules, pkg, blockingIds, focusOn)`.

- [ ] Failing tests: round trip; unreadable JSON; validation (no apps, no limit, 14-minute schedule, reel 50); free/lapse keeps oldest and strips strict and reel; 10-rule cap; presets; Post Mode refused for strict-blocking and focus.
- [ ] Implement, run `flutter test test/blocker_rule_test.dart`, commit.

### Task 2: Decision function (Kotlin, TDD)

**Files:** `android/app/src/main/kotlin/com/port443/kaal/blocker/Decide.kt`, `android/app/src/test/kotlin/com/port443/kaal/blocker/DecideTest.kt`, `android/app/build.gradle.kts` (junit)

**Produces:** `data class Rule`, `data class Now(day: Int /*1=Mon*/, minute: Int)`, `scheduleActive(rule, now)`, `decideApp(rules, pkg, now, usedSec: Map, focusOn, focusApps): Block?`, `decideReel(rules, pkg, now, reels: Map): Block?`, `data class Block(ruleId, ruleName, strict)`.

- [ ] Failing tests: schedule inside/outside; past midnight belongs to start day; shared daily limit; schedule + limit on one rule; focus; strict wins when two rules match; reel limit 0 and 100; disabled rule.
- [ ] Implement, run `gradlew :app:testDebugUnitTest`, commit.

### Task 3: Service and channel (Kotlin)

**Files:** `blocker/BlockerStore.kt` (config, day counters, overrides), `blocker/BlockerService.kt` (foreground app, 5 s usage tick, reel swipes, overlay), `blocker/BlockerChannel.kt`, `MainActivity.kt`, `src/debug/AndroidManifest.xml`, `src/main/AndroidManifest.xml` (launcher `<queries>`), `res/xml/blocker_service.xml`, `res/values/strings.xml`

**Produces:** channel `taskera/blocker`: `status -> {available, enabled}`, `openSettings`, `apps -> [{pkg,label}]`, `apply(json)`, `stats -> {usedSec, reels, resisted, overrides, blockingRuleIds}`, `unlock({pkg, minutes})`.

Config JSON: `{"rules":[…], "focusApps":[…], "focusLock":bool, "focusUntilMs":int, "topTask":String}`.

- [ ] Implement, build the debug APK, commit.

### Task 4: Provider and channel (Dart)

**Files:** `lib/blocker/blocker_provider.dart`, `lib/screens/focus/focus_session_modal.dart`, `lib/app` startup hook

**Produces:** `blockerProvider` (`BlockerState{rules, focusLock, focusApps, unreadable}`; `save`, `remove`, `setFocus`, `push`), `blockerAvailableProvider`, `BlockerChannel`.

- [ ] Push config on change, on Pro change and on top-task change; set `focusUntilMs` on focus-session start, clear on pause, end and close. Commit.

### Task 5: Screen

**Files:** `lib/blocker/blocker_screen.dart`, `lib/blocker/rule_editor.dart`, `lib/routing/{routes,app_router}.dart`, `lib/screens/settings/settings_screen.dart`, `test/blocker_screen_test.dart`

- [ ] Setup with disclosure and consent, rules list, Sleep presets, Focus lock, Post Mode, Today, "Blocking is off" banner. Widget test: renders, and the disclosure shows before settings open. Commit.

### Task 6: Verify on the emulator

- [ ] `flutter analyze`, `flutter test`, Kotlin tests.
- [ ] On `Pixel_4_XL`: enable the service, block Chrome by schedule and by time limit, override, strict, Focus lock with Kaal killed, permission revoked.
- [ ] Record what was not verified (reel detection needs a phone with the real apps).
