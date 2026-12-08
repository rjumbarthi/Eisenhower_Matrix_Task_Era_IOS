# Typography — `lib/theme/kaal_type.dart`

Fonts: UI = `KaalType.fontFamily` (default **Inter**, user-selectable);
numbers = `numberFontFamily` (default **Fraunces**). Access via
`KaalTheme.of(context).type` / `.fontFamily`. Never hardcode a family name.

Scale (logical px): xs 9 · sm 11 · md 13 · lg 15 · xl 19 · x2l 23 · hero 30.

| Getter | Spec | Use |
|---|---|---|
| `topBarTitle` | 600 · 23 · ls −0.5 · h1 | tab top bar title |
| `topBarSubtitle` | 400 · 11 · ls 0.2 | tab top bar subtitle |
| `display` | 600 · 30 · h1.1 | display headings |
| `section` | 600 · 15 | section label |
| `sgrpTitle` | 600 · 13 | settings group title |
| `body` / `bodyMedium` | 400/500 · 13 · h1.3 | body text |
| `label` | 400 · 11 | row labels, secondary |
| `tag` | 600 · 9 · ls 0.2 | pills / tags |
| `number` | numbers font · 700 · 23 · tabular | stat numbers |
| `quadrantCount` | numbers font · 700 · 19 | quadrant badges |
| `pomodoroTimer` | numbers font · 750 · 46 | timer |

Observed inline patterns to copy (not on the getter list):
- Focus sub-screen title (Goals `_SubHeader`): numbers font, wght 600, 19, ls −0.5, h1.1, `ink`.
- Sub-screen subtitle: UI font, 12, h1.3, `ink3`.
- Small caps section label (Focus `_ProgressCard`): 11, w700, ls 0.4, uppercase, `ink3`.

Global text scale: `KaalThemeData.fontSizeScale` (Settings). Do not change.
