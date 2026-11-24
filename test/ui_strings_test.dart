import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/l10n/app_strings.dart';
import 'package:kaal_app/l10n/ui_strings.dart';

void main() {
  test('every UI string has all 10 translations', () {
    for (final e in uiStrings.entries) {
      expect(e.value.length, 10, reason: e.key);
      expect(e.value.every((t) => t.trim().isNotEmpty), isTrue, reason: e.key);
    }
  });

  test('templates keep every {placeholder} in every language', () {
    final ph = RegExp(r'\{\w+\}');
    for (final e in uiStrings.entries) {
      final need = ph.allMatches(e.key).map((m) => m[0]).toSet();
      for (final t in e.value) {
        expect(ph.allMatches(t).map((m) => m[0]).toSet(), need, reason: '${e.key} -> $t');
      }
    }
  });

  test('tr falls back to English and translates known keys', () {
    expect(const AppStrings(0).tr('Glass opacity'), 'Glass opacity');
    expect(const AppStrings(2).tr('Glass opacity'), 'Glas-Deckkraft');
    expect(const AppStrings(2).tr('Not a key'), 'Not a key');
  });
}
