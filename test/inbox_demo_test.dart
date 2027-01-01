import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kaal_app/data/database.dart';
import 'package:kaal_app/data/providers/database_provider.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/screens/inbox/inbox_screen.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:kaal_app/theme/kaal_theme.dart';

void main() {
  testWidgets('the example email adds a task and a habit', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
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
              child: const Material(child: InboxScreen())),
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('Gym this week?'), findsOneWidget);
    await tester.tap(find.text('+ Add').first);
    await tester.pump();
    await tester.tap(find.text('+ Add'));
    await tester.pump();
    expect(find.text('✓ Added'), findsNWidgets(2));
    await tester.runAsync(() async {
      expect((await db.tasksDao.watchAll().first).single.title, 'Book the first gym session');
      expect((await db.habitsDao.watchAll().first).single.name, 'Work out 30 minutes');
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(db.close);
  });
}
