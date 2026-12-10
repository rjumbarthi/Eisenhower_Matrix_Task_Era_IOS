import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/domain/rewards/challenges.dart';

void main() {
  final wed = DateTime(2026, 12, 9); // Wednesday
  RpUnit f(int day) => RpUnit('fitness', DateTime(2026, 12, day));

  test('weekly count uses the Monday–Sunday week only', () {
    final p = challengeProgress([f(6), f(7), f(8), f(9), f(14)], wed); // Sun 6 = last week, Mon 14 = next
    expect(p[0].count, 3); // Mon 7, Tue 8, Wed 9
    expect(p[0].reached!.points, 10);
    expect(p[0].next!.threshold, 4);
  });

  test('highest tier reached, next tier, and max', () {
    final p = challengeProgress([f(7), f(8), f(9), f(10)], wed)[0];
    expect(p.reached!.points, 15);
    expect(p.next!.points, 20);
    final full = challengeProgress([for (var d = 7; d <= 13; d++) f(d)], wed)[0];
    expect(full.reached!.points, 20);
    expect(full.next, isNull);
  });

  test('30-day window counts distinct days across challenges', () {
    final units = [f(1), RpUnit('tasks', DateTime(2026, 12, 1)), f(2), RpUnit('tasks', DateTime(2026, 12, 3))];
    expect(challengeProgress(units, wed)[2].count, 3);
    // window resets after 30 days from the first unit
    expect(challengeProgress(units, DateTime(2026, 12, 31))[2].count, 0);
  });

  test('no units, nothing reached', () {
    final p = challengeProgress(const [], wed);
    expect(p.map((c) => c.count), [0, 0, 0]);
  });
}
