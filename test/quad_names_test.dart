import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/settings/kaal_settings.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:kaal_app/widgets/quad_names.dart';

void main() {
  testWidgets('custom quadrant names persist; blank falls back to default', (t) async {
    SharedPreferences.setMockInitialValues({});
    final p = await SharedPreferences.getInstance();
    ProviderContainer open() => ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(p)]);
    final a = open();
    final en = AppStrings(0);
    final def = resolveQuadName(a.read(kaalSettingsProvider), en, 1);
    a.read(kaalSettingsProvider.notifier).setQuadNames([' Fires ', '', '', '']);
    a.read(kaalSettingsProvider.notifier).toggle('quadColors', false); // must not drop names
    final b = open();
    final s = b.read(kaalSettingsProvider);
    expect(resolveQuadName(s, en, 1), 'Fires');
    expect(resolveQuadName(s, en, 2), 'Important');
    b.read(kaalSettingsProvider.notifier).setQuadNames(['', '', '', '']);
    expect(resolveQuadName(b.read(kaalSettingsProvider), en, 1), def);
    await t.pump(const Duration(seconds: 10)); // flush analytics debounce
    a.dispose();
    b.dispose();
  });
}
