import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/blocker/blocker_provider.dart';
import 'package:kaal_app/blocker/blocker_screen.dart';
import 'package:kaal_app/data/providers/dtn_provider.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:kaal_app/theme/kaal_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('consent is asked before Accessibility settings open', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(blockerChannel, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'status' => {'available': true, 'enabled': false, 'reelApps': <String>[]},
        'apps' => <Map>[],
        'stats' => <String, Object>{},
        _ => null,
      };
    });
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        dtnTaskProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        builder: (context, child) => AppL10n(
          strings: const AppStrings(0),
          child: KaalTheme(data: KaalThemeData.fromMode(KaalThemeMode.glass), child: child!),
        ),
        home: const BlockerScreen(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Set up the blocker'), findsOneWidget);

    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(find.text('Before you turn this on'), findsOneWidget);
    expect(calls, isNot(contains('openSettings')));

    await tester.tap(find.text('I agree'));
    await tester.pumpAndSettle();
    expect(calls, contains('openSettings'));
  });
}
