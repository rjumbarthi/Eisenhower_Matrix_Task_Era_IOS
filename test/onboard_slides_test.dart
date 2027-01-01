import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/screens/onboarding/onboard_screen.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:kaal_app/theme/kaal_theme.dart';
import 'package:drift/native.dart';
import 'package:kaal_app/data/database.dart';
import 'package:kaal_app/data/providers/database_provider.dart';

void main() {
  testWidgets('one-page onboarding, then tasks, then the first-task screen', (tester) async {
    SharedPreferences.setMockInitialValues({'kaal.tourSeen': true});
    final db = AppDatabase(NativeDatabase.memory());
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(initialLocation: '/onboard', routes: [
      GoRoute(path: '/onboard', builder: (_, __) => const OnboardScreen()),
      GoRoute(path: '/tasks', builder: (_, __) => const Text('TASKS')),
      GoRoute(path: '/first-task', builder: (_, __) => const Text('FIRST')),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (c, w) => AppL10n(
            strings: AppStrings(0),
            child: KaalTheme(data: KaalThemeData.fromMode(KaalThemeMode.dark), child: w!)),
      ),
    ));
    expect(find.text('Let the app know who you are'), findsOneWidget);
    expect(find.text('Which hand do you use?'), findsOneWidget); // all on one page
    expect(find.text('Next'), findsNothing);
    await tester.tap(find.text('Start using TaskEra →'));
    // Database reads finish on the real event loop.
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.text('TASKS'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(find.text('FIRST'), findsOneWidget);
    await tester.runAsync(db.close);
  });
}
