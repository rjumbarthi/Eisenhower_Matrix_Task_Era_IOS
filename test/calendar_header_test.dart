import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kaal_app/data/providers/calendar_provider.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/theme/kaal_colors.dart';
import 'package:kaal_app/theme/kaal_motion.dart';
import 'package:kaal_app/theme/kaal_shape.dart';
import 'package:kaal_app/theme/kaal_type.dart';
import 'package:kaal_app/theme/kaal_theme.dart';
import 'package:kaal_app/widgets/calendar_top_bar.dart';

void main() {
  test('view steps clamp to the month and ranges cover it', () {
    final jan = CalendarView(day: DateTime(2026, 1, 31));
    expect(jan.step(1).day, DateTime(2026, 2, 28));
    expect(jan.step(-1).day, DateTime(2025, 12, 31));
    expect(jan.range, (DateTime(2026, 1), DateTime(2026, 2)));
    final week = jan.copyWith(month: false); // a Saturday
    expect(week.range, (DateTime(2026, 1, 25), DateTime(2026, 2, 1)));
    expect(week.step(1).day, DateTime(2026, 2, 7));
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('header fits $width and the month lines up with the subtitle', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          calendarViewEventsProvider.overrideWithValue(const []),
          calendarViewProvider.overrideWith((_) => CalendarView(day: DateTime(2026, 9, 15))),
        ],
        child: _themed(CalendarTopBar(
            title: 'Calendar',
            actions: [for (var i = 0; i < 3; i++) const SizedBox(width: 38, height: 38)])),
      ));
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.text('September')).dx,
          closeTo(tester.getTopLeft(find.text('0 events')).dx,
              // The test font is one em per glyph, so narrow widths scale the group down.
              width >= 430 ? 0.5 : 10));
      // Month/Week toggle stays pinned right: its right edge clears the screen edge.
      expect(tester.getTopRight(find.text('Week')).dx, lessThan(width));
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pump();
      expect(find.text('October'), findsOneWidget);
      await tester.tap(find.text('0 events'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('leaf location tells a pushed sub-screen from the tab root', (tester) async {
    String? leaf;
    final router = GoRouter(initialLocation: '/cal', routes: [
      ShellRoute(builder: (_, _, c) => c, routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, _, shell) {
            leaf = GoRouter.of(context).routerDelegate.currentConfiguration.last.matchedLocation;
            return shell;
          },
          branches: [
            StatefulShellBranch(routes: [
              GoRoute(path: '/cal', builder: (_, _) => const SizedBox(), routes: [
                GoRoute(path: 'sub', builder: (_, _) => const SizedBox()),
              ]),
            ]),
          ],
        ),
      ]),
    ]);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(leaf, '/cal');
    router.push('/cal/sub');
    await tester.pumpAndSettle();
    expect(leaf, '/cal/sub');
    router.pop();
    await tester.pumpAndSettle();
    expect(leaf, '/cal');
  });
}

Widget _themed(Widget child) => MaterialApp(
      home: AppL10n(
        strings: const AppStrings(0),
        child: KaalTheme(
          data: KaalThemeData(
            colors: KaalColors.dark, type: KaalType(), shape: const KaalShape(),
            motion: const KaalMotion(), mode: KaalThemeMode.dark),
          child: Scaffold(body: child),
        ),
      ),
    );
