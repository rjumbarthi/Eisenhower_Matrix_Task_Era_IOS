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

  test('avatar frame tiers unlock at 5, 10, 20, 30 and only go up', () {
    expect(avatarFrameForLevel(4), isNull);
    expect([5, 9, 10, 19, 20, 29, 30, 99].map(avatarFrameForLevel), [2, 2, 1, 1, 3, 3, 4, 4]);
  });
}
