import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/screens/search_screen.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:kaal_app/theme/kaal_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kaal_app/blocker/blocker_provider.dart';
import 'package:kaal_app/data/providers/databases_provider.dart';
import 'package:kaal_app/data/providers/habits_provider.dart';
import 'package:kaal_app/data/providers/notes_provider.dart';
import 'package:kaal_app/data/providers/tasks_provider.dart';

void main() {
  testWidgets('a setting is found by name', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        blockerVisibleProvider.overrideWithValue(false),
        allTasksProvider.overrideWith((_) => const Stream.empty()),
        notesProvider.overrideWith((_) => const Stream.empty()),
        habitsProvider.overrideWith((_) => const Stream.empty()),
        databasesProvider.overrideWith((_) => const Stream.empty()),
        allDbRowsProvider.overrideWith((_) => const Stream.empty()),
        allDbPropertiesProvider.overrideWith((_) => const Stream.empty()),
      ],
      child: KaalTheme(
        data: KaalThemeData.fromMode(KaalThemeMode.dark),
        child: AppL10n(
          strings: AppStrings(0),
          child: const MaterialApp(home: Scaffold(body: SearchScreen())),
        ),
      ),
    ));
    await tester.enterText(find.byType(TextField).last, 'wallpaper dim');
    await tester.pump();
    expect(find.text('Wallpaper dim'), findsOneWidget);
    expect(find.text('Display'), findsOneWidget); // the group it is under
  });
}
