import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/screens/onboarding/intro_slides_screen.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:kaal_app/theme/kaal_theme.dart';

void main() {
  testWidgets('six slides, each laid out without overflow', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        builder: (c, w) => AppL10n(
            strings: AppStrings(0),
            child: KaalTheme(data: KaalThemeData.fromMode(KaalThemeMode.dark), child: w!)),
        home: const IntroSlidesScreen(),
      ),
    ));
    for (var i = 1; i < 6; i++) {
      if (i == 4) expect(find.text('Coins & rewards'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Analytics & History'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
  });
}
