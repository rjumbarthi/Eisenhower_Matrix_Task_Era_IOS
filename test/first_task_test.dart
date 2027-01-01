import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kaal_app/data/database.dart';
import 'package:kaal_app/data/providers/database_provider.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/screens/onboarding/first_task_screen.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:kaal_app/theme/kaal_theme.dart';
import 'package:kaal_app/widgets/celebration.dart';

void main() {
  testWidgets('first task is saved in Q1 and shown back', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
      ],
      child: MaterialApp(
        builder: (c, w) => AppL10n(
            strings: AppStrings(0),
            child: KaalTheme(data: KaalThemeData.fromMode(KaalThemeMode.dark), child: w!)),
        home: const FirstTaskScreen(),
      ),
    ));
    await tester.enterText(find.byType(TextField), '  Call the bank  ');
    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();

    expect(find.text('Call the bank'), findsOneWidget);
    expect(find.text('DO THIS TASK NOW'), findsOneWidget);
    final task = (await tester.runAsync(() => db.select(db.tasks).get()))!.single;
    expect((task.title, task.quadrant), ('Call the bank', 1));
    await tester.tap(find.text(AppStrings(0).continueLabel));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Celebration), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });
}
