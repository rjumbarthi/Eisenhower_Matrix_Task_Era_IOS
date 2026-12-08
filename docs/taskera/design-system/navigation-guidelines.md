# Navigation

- Router: go_router, `lib/routing/app_router.dart`; paths in `lib/routing/routes.dart` (`KaalRoutes`).
- Tabs are `StatefulShellBranch`es inside `AppShell` with the floating
  `KaalBottomNav` (glass pill over wallpaper, no black band).
- Sub-screens are child `GoRoute`s of their tab, built with
  `slideRightPage(child: …, state: s)` (220 ms slide). They inherit the parent
  tab's top bar and add their own sub-header (back button + title + subtitle).
- Navigate with `context.go(KaalRoutes.x)`; back with `context.pop()`.
- Detail flows on wide screens use `DualPaneLayout` with a pane-selection
  provider (Goals: `goalPaneProvider`); on phones they push a route.
- No bottom nav on onboarding/auth routes.
