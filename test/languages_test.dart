import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/l10n/languages.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every added language loads and translates', () async {
    for (var i = kBuiltInLanguages; i < kLanguages.length; i++) {
      await AppStrings.load(i);
      final s = AppStrings(i);
      expect(s.tr('Settings'), isNot(''), reason: languageCodeAt(i));
      expect(s.tasks, isNot('Tasks'), reason: languageCodeAt(i));
    }
  });
}
