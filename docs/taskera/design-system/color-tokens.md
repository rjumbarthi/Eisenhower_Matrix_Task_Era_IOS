# Color Tokens — `lib/theme/kaal_colors.dart`

Access: `KaalTheme.of(context).colors`. Modes: **glass** (default), dark, light.
`KaalThemeData.fromMode` applies the user's glass opacity, accent, plain-text and
contrast settings — always read the resolved instance, never `KaalColors.glass`.

| Token | Glass/Dark | Light | Use |
|---|---|---|---|
| `bg` | transparent | transparent | screen background (wallpaper shows) |
| `surf` | white 13% | white 90% | glass card fill |
| `surf2` | white 5% | black 7% | neutral fill (no semantic colour) |
| `surf3` | white 18% | white 72% | progress track |
| `bdr` / `bdr2` | white 18% / 22% | black 14% / 23% | borders |
| `bdr0` | white 10% | black 8% | neutral border |
| `ink`…`ink4` | F2F2F7 → 7E7E8A | 111113 → 68686E | text, primary → faint |
| `successFg` | 9FCD44 | 3F7A00 | positive values |
| `labelMuted` | white 50% | 5C5C61 | muted captions |
| `accent`, `accent2`, `accentBg` | user accent (default 0A84FF) | | interactive accent |

Static semantics: `q1` F25022 · `q2` 7FBA00 · `q3` 00A4EF · `q4` FFB900 ·
`warn` FF6B6B · `success` 9FCD44 · `acc` 0A84FF.

Rules:
- Semantic text colour goes through `colors.textOrPlain(c)` (WCAG nudge + plain-text mode).
- Tinted card = semantic colour ~0x0F–0x12 fill + 0x33 border; children transparent.
- No new hues, gradients or backgrounds without approval.
