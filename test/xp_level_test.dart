import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/data/providers/xp_provider.dart';

void main() {
  test('level curve starts at 0 and strictly increases', () {
    expect(xpForLevel(1), 0);
    for (var l = 1; l < 100; l++) {
      expect(xpForLevel(l + 1), greaterThan(xpForLevel(l)), reason: 'level $l');
    }
  });

  test('levelForXp and levelProgress agree with the curve', () {
    expect(levelForXp(0), 1);
    for (var l = 1; l < 50; l++) {
      expect(levelForXp(xpForLevel(l)), l);
      expect(levelForXp(xpForLevel(l + 1) - 1), l);
      expect(levelProgress(xpForLevel(l)), 0);
    }
  });
}
