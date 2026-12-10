# Design System Audit — 2026-12-08

Source of truth: the shipping code on `phase1/foundation` (1.0.9+55). Every
value in this folder is quoted from a file; nothing is invented.

| Area | Source file(s) |
|---|---|
| Theme provider | `lib/theme/kaal_theme.dart` — `KaalTheme.of(context)` → `KaalThemeData` (colors, type, shape, motion, mode, fontFamily, fontSizeScale, glassBlur) |
| Colors | `lib/theme/kaal_colors.dart` — 3 modes: glass (default), dark, light |
| Typography | `lib/theme/kaal_type.dart` — scale 9/11/13/15/19/23/30 + named styles |
| Radii | `lib/theme/kaal_shape.dart` |
| Motion | `lib/theme/kaal_motion.dart` |
| Fonts | `pubspec.yaml`: Inter, Fraunces, Caveat Brush, Finger Paint |
| Layout | `lib/util/platform_layout.dart`, `lib/widgets/dual_pane.dart`, `lib/widgets/app_shell.dart` |
| Widgets | `lib/widgets/*` (see components-inventory.md) |

## Findings (verified)

1. **Tokens exist but screens often inline values.** E.g. Goals sub-header uses
   `fontSize: 19` + `numberFontFamily` + `wght 600` directly; its subtitle uses
   `fontSize: 12`, which is not on the `KaalType` scale. `_DtnEmpty` uses 17 and
   15. New code should prefer `KaalType` getters and, where an existing screen
   inlines a value, copy that screen exactly rather than "correcting" it.
2. **Several useful widgets are private to one screen** (`_SubHeader` in
   goals_screen, `_ProgressCard`, `_UtilCard`, `_DtnEmpty` in focus_screen).
   Reusing them requires extracting them to `lib/widgets/` — a refactor of the
   owning screen, which needs approval.
3. **No shared empty / loading / error components.** Each screen builds its own.
4. **Hardcoded semantic tints** (e.g. `Color(0x0F7FBA00)`) are the established
   card pattern: semantic colour @ ~6–7% fill, @ 20% (0x33) border.
5. Reference PNG package (`taskera_pkg/screens_png`) is not in this checkout;
   the screenshot harness output (`screenshots/`) is the available baseline.

## MVP reward screens — reuse map (added 2026-12-10)

No new tokens, fonts, colors or components are needed for the remaining MVP UI (`../roadmap/implementation-roadmap.md` R1–R2). Every piece reuses what is already in the code:

| New UI piece | Reuse | Source |
|---|---|---|
| RP HISTORY section on Rewards | `_Caps` section label + `_CodeRow`-style rows (title · signed delta · date) | `lib/screens/profile/rewards_screen.dart` |
| Rewards header balance | `KaalSubHeader` subtitle (already "{n} RP available") | `lib/widgets/kaal_sub_header.dart` |
| Offer category / "Partner deal" tags | `KaalPill` | `lib/widgets/kaal_pill.dart` |
| Terms / instructions / expiry in the redeem sheet | Existing `t.type.label` + `colors.ink3` text style used for the offer description | `rewards_screen.dart` `_RedeemSheet` |
| Progress visuals | `ProgressRing`, `_Card` (semantic tint 0x0F bg / 0x33 border) | `lib/screens/focus/progress_screen.dart` |

**[R]** If two screens end up needing `_Card` and `_Caps`, promote them to `lib/widgets/` at that point. Not before.
