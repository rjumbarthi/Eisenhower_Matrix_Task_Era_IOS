import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/theme/kaal_theme.dart';
import 'package:kaal_app/widgets/guided_tour.dart';

void main() {
  testWidgets('seven steps: Focus swipes with Tasks, Goals is tapped from Focus', (tester) async {
    late BuildContext context;
    final router = GoRouter(initialLocation: '/tasks', routes: [
      for (final path in ['/tasks', '/habits', '/cal', '/notes', '/focus', '/focus/goals'])
        GoRoute(path: path, builder: (c, _) {
          if (path == '/tasks') context = c;
          return Material(
              key: ValueKey(path),
              child: path == '/focus' ? SizedBox(key: focusGoalsKey, height: 80) : Text(path));
        }),
    ]);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (c, w) => AppL10n(
            strings: AppStrings(0),
            child: KaalTheme(data: KaalThemeData.fromMode(KaalThemeMode.dark), child: w!)),
      ),
    ));
    String at() => router.routerDelegate.currentConfiguration.uri.path;
    // The flashing arrow repeats for ever, so no pumpAndSettle.
    Future<void> wait(int ms) async {
      await tester.pump();
      await tester.pump(Duration(milliseconds: ms));
      await tester.pump(const Duration(milliseconds: 400));
    }

    showGuidedTour(context);
    await wait(100);
    expect(find.text('Step 1 of 7'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('Next'));
      await wait(100);
    }
    expect(find.text('Focus dashboard'), findsOneWidget);
    expect(at(), '/focus');
    await wait(1200);
    expect(at(), '/tasks'); // swiped across
    await wait(1200);
    expect(at(), '/focus'); // and back

    await tester.tap(find.text('Next'));
    await wait(100);
    expect(at(), '/focus');
    await wait(600);
    expect(find.byIcon(Icons.touch_app_rounded), findsOneWidget);
    await wait(1500);
    expect(at(), '/focus/goals');
    await tester.tap(find.text('Next'));
    await wait(100);
    expect(at(), '/tasks');
    for (final title in ['Which hand do you use?', 'Left-handed']) {
      expect(find.text(title), findsOneWidget);
    }
    await tester.tap(find.text('Get started'));
    await wait(100);
    expect(at(), '/tasks');
    expect(tester.takeException(), isNull);
  });
}
