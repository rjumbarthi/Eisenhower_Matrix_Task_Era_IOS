import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/blocker/block_rule.dart';

BlockRule rule(String id, {int createdAt = 0, bool strict = false, int? reel, int? daily = 30}) =>
    BlockRule(id: id, name: id, apps: const ['a.app'], createdAt: createdAt,
        strict: strict, reelLimit: reel, dailyMinutes: daily);

void main() {
  test('rules survive a round trip', () {
    final r = BlockRule(id: '1', name: 'Work', apps: const ['a', 'b'], days: const {1, 5},
        startMin: 540, endMin: 1020, dailyMinutes: 20, reelLimit: 100, strict: true, createdAt: 7);
    expect(decodeRules(encodeRules([r]))!.single.toJson(), r.toJson());
  });

  test('no stored rules is empty, unreadable rules is null', () {
    expect(decodeRules(null), isEmpty);
    expect(decodeRules('{nonsense'), isNull);
    expect(decodeRules('[{"id":1}]'), isNull);
  });

  test('validation', () {
    BlockRule r({List<String> apps = const ['a'], int? start, int? end, int? daily, int? reel}) =>
        BlockRule(id: '1', name: 'n', apps: apps, startMin: start, endMin: end,
            dailyMinutes: daily, reelLimit: reel);
    expect(r(apps: const [], daily: 5).error, isNotNull);
    expect(r().error, isNotNull, reason: 'no limit');
    expect(r(start: 60, end: 74).error, isNotNull, reason: '14 minutes');
    expect(r(start: 60, end: 75).error, isNull);
    expect(r(start: 1435, end: 10).error, isNull, reason: '15 minutes over midnight');
    expect(r(reel: 50).error, isNotNull);
    expect(r(reel: 1001).error, isNotNull);
    expect(r(reel: 0).error, isNull);
    expect(r(reel: 100).error, isNull);
  });

  test('free and lapsed users get the oldest rule, without strict or reel limit', () {
    final rules = [rule('new', createdAt: 2), rule('old', createdAt: 1, strict: true, reel: 100)];
    expect(effectiveRules(rules, true).where((r) => r.enabled), hasLength(2));
    final free = effectiveRules(rules, false).where((r) => r.enabled).single;
    expect(free.id, 'old');
    expect(free.strict, isFalse);
    expect(free.reelLimit, isNull);
    expect(rules.last.strict, isTrue, reason: 'stored rules are not rewritten');
  });

  test('a rule that only had a reel limit is switched off when Pro lapses', () {
    expect(effectiveRules([rule('r', reel: 100, daily: null)], false).single.enabled, isFalse);
  });

  test('rule limits', () {
    expect(canAddRule(const [], false), isTrue);
    expect(canAddRule([rule('1')], false), isFalse);
    expect(canAddRule(List.generate(9, (i) => rule('$i')), true), isTrue);
    expect(canAddRule(List.generate(10, (i) => rule('$i')), true), isFalse);
  });

  test('sleep presets are valid once apps are chosen', () {
    expect(sleepPresets.map((p) => p.name), ['Wind-down', 'Overnight', 'Morning']);
    for (final p in sleepPresets) {
      expect(p.copyWith(apps: const ['a']).error, isNull);
      expect(p.days, hasLength(7));
    }
    expect((sleepPresets[1].startMin, sleepPresets[1].endMin), (1350, 390));
  });

  test('post mode', () {
    final rules = [rule('s', strict: true)];
    expect(postModeAllowed(rules, 'a.app', const {}, false), isTrue);
    expect(postModeAllowed(rules, 'a.app', const {'s'}, false), isFalse);
    expect(postModeAllowed(rules, 'other', const {'s'}, false), isTrue);
    expect(postModeAllowed(const [], 'a.app', const {}, true), isFalse);
  });
}
