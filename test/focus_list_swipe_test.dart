import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kaal_app/data/database.dart';
import 'package:kaal_app/data/providers/database_provider.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/screens/focus/focus_list_screen.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:kaal_app/theme/kaal_theme.dart';

void main() {
  testWidgets('swipes move between the list tabs', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    final router = GoRouter(initialLocation: '/list', routes: [
      GoRoute(path: '/list', builder: (_, _) => const Material(child: FocusListScreen())),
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
    await tester.pump();
    expect(find.text("Today's Plan"), findsOneWidget);
    await tester.flingFrom(const Offset(500, 400), const Offset(-300, 0), 1000);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Active Tasks'), findsOneWidget);
    await tester.flingFrom(const Offset(300, 400), const Offset(300, 0), 1000);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text("Today's Plan"), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(db.close);
  });

  testWidgets('the day plan runs from top to bottom in time order', (tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    final n = DateTime.now();
    await tester.runAsync(() async {
      for (final (title, due) in [
        ('Untimed', DateTime(n.year, n.month, n.day)),
        ('Evening', DateTime(n.year, n.month, n.day, 18)),
        ('Morning', DateTime(n.year, n.month, n.day, 8)),
        ('Carried', DateTime(n.year, n.month, n.day - 1, 20)),
      ]) {
        await db.tasksDao.insertTask(TasksCompanion(
            title: Value(title), quadrant: const Value(1), dueDate: Value(due)));
      }
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
      ],
      child: MaterialApp(
        home: AppL10n(
          strings: AppStrings(0),
          child: KaalTheme(
              data: KaalThemeData.fromMode(KaalThemeMode.dark),
              child: const Material(child: FocusListScreen())),
        ),
      ),
    ));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    final y = [for (final t in ['Carried', 'Morning', 'Evening', 'Untimed'])
        tester.getTopLeft(find.text(t)).dy];
    expect(y, [...y]..sort());
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(db.close);
  });
}
