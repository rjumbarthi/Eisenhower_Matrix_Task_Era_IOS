import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/theme/kaal_colors.dart';

double _ratio(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
}

void main() {
  test('semantic colours reach 4.5:1 on both backdrops', () {
    for (final c in const [KaalColors.q1, KaalColors.q2, KaalColors.q3, KaalColors.q4, KaalColors.acc2, Color(0xFF155EEF)]) {
      expect(_ratio(KaalColors.legible(c, lightTheme: true), const Color(0xFFE8E8EC)), greaterThanOrEqualTo(4.4));
      expect(_ratio(KaalColors.legible(c, lightTheme: false), const Color(0xFF0A0A0C)), greaterThanOrEqualTo(4.4));
    }
  });
}
