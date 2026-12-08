# Responsive

Source: `lib/util/platform_layout.dart`, `lib/widgets/dual_pane.dart`, `lib/widgets/app_shell.dart`.

| Context | Rule |
|---|---|
| Phone (Android/iOS) | full width, `SafeArea`, nav lifted above gesture bar |
| Desktop / web (`isCenteredLayout`) | content column centred at `maxWidth 480`, wallpaper bleeds |
| Mobile width ≥ 600 (`DualPane.isActive`) | list/detail split, left pane 42% — covers iPad, foldables, iPhone Duo unfolded |

iPhone Duo: Apple publishes no hinge API; unfolding only grows the window, so
the width breakpoint is the supported mechanism (comment in `dual_pane.dart`).

Rules: never stretch phone cards across a tablet — split instead; keep scroll
bottom padding 100 for the nav; respect `MediaQuery.padding` for safe areas.
