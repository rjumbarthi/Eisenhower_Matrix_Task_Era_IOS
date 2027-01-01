import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:kaal_app/theme/kaal_theme.dart';
import 'package:kaal_app/widgets/kaal_bottom_nav.dart';

void main() {
  testWidgets('Focus shows on Tasks for a moment, then slides away', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(initialLocation: '/tasks', routes: [
      GoRoute(path: '/tasks', builder: (_, _) =>
          const Material(child: Center(child: KaalBottomNav(currentTab: KaalTab.tasks)))),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (c, w) => AppL10n(
            strings: AppStrings(0),
            child: KaalTheme(data: KaalThemeData.fromMode(KaalThemeMode.dark), child: w!)),
      ),
    ));
    final hint = find.bySemanticsLabel(RegExp('‹'));
    expect(find.text('‹ Focus'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1300));
    expect(find.text('‹ Focus'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1900));
    await tester.pumpAndSettle();
    expect(find.text('‹ Focus'), findsNothing);
    expect(hint, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Focus stays in the bar on Focus and slides away on Tasks', (tester) async {
    SharedPreferences.setMockInitialValues({'kaal.focusVisited': true});
    final prefs = await SharedPreferences.getInstance();
    final tab = ValueNotifier(KaalTab.focus);
    await tester.pumpWidget(ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        home: AppL10n(
          strings: AppStrings(0),
          child: KaalTheme(
            data: KaalThemeData.fromMode(KaalThemeMode.dark),
            child: Material(child: Center(child: ValueListenableBuilder(
              valueListenable: tab,
              builder: (_, t, _) => KaalBottomNav(currentTab: t),
            ))),
          ),
        ),
      ),
    ));
    expect(find.text('Focus'), findsOneWidget);
    final full = tester.getCenter(find.text('Tasks')).dx;
    tab.value = KaalTab.tasks;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('‹ Focus'), findsOneWidget); // part way out
    await tester.pumpAndSettle();
    expect(find.textContaining('Focus'), findsNothing);
    expect(tester.getCenter(find.text('Tasks')).dx, lessThan(full));
    tab.value = KaalTab.focus;
    await tester.pumpAndSettle();
    expect(find.text('Focus'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bar narrows on a screen touch and widens on a bar tap or tab change', (tester) async {
    SharedPreferences.setMockInitialValues({'kaal.focusVisited': true});
    final prefs = await SharedPreferences.getInstance();
    final tab = ValueNotifier(KaalTab.tasks);
    await tester.pumpWidget(ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        home: AppL10n(
          strings: AppStrings(0),
          child: KaalTheme(
            data: KaalThemeData.fromMode(KaalThemeMode.dark),
            child: Material(child: Align(alignment: Alignment.bottomCenter, child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ValueListenableBuilder(
                valueListenable: tab,
                builder: (_, t, _) => KaalBottomNav(currentTab: t),
              ),
            ))),
          ),
        ),
      ),
    ));
    final screen = tester.getSize(find.byType(Material).first).width;
    double width() => tester.getSize(find.byType(AnimatedContainer)).width / screen;
    expect(width(), closeTo(0.90, 0.001));
    await tester.tapAt(const Offset(100, 100));
    await tester.pumpAndSettle();
    expect(width(), closeTo(0.76, 0.001));
    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    expect(width(), closeTo(0.90, 0.001));
    await tester.tapAt(const Offset(100, 100));
    await tester.pumpAndSettle();
    tab.value = KaalTab.calendar;
    await tester.pumpAndSettle();
    expect(width(), closeTo(0.90, 0.001));
    expect(tester.takeException(), isNull);
  });
}
