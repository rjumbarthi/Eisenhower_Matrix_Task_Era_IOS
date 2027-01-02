import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/l10n/app_l10n.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/screens/settings/connect_ai_screen.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:kaal_app/theme/kaal_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('server address is hidden until the user agrees', (tester) async {
    SharedPreferences.setMockInitialValues({});
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied = (c.arguments as Map)['text'] as String;
      return null;
    });
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        builder: (context, child) => AppL10n(
          strings: const AppStrings(0),
          child: KaalTheme(data: KaalThemeData.fromMode(KaalThemeMode.glass), child: child!),
        ),
        home: const ConnectAiScreen(),
      ),
    ));
    await tester.pump();
    expect(find.textContaining('/functions/v1/mcp'), findsNothing);
    await tester.tap(find.text('I agree'));
    await tester.pump();
    expect(find.textContaining('/functions/v1/mcp'), findsOneWidget);
    expect(prefs.getBool('connect_ai_agreed'), true);
    await tester.scrollUntilVisible(find.text('Copy prompt'), 100,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Copy prompt'));
    await tester.pump();
    await tester.tap(find.text('Copy prompt'));
    await tester.pump();
    expect(copied, contains('TaskEra connector'));
    expect(find.text('Copied'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Use your own API key'), 100,
        scrollable: find.byType(Scrollable).first);
  });
}
