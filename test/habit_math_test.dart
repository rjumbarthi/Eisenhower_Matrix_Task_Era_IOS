import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/data/habit_math.dart';
import 'package:kaal_app/data/providers/conflicts_provider.dart';

void main() {
  final now = DateTime(2026, 12, 3, 10); // Thursday
  DateTime ago(int n) => DateTime(now.year, now.month, now.day - n);
  Map<DateTime, bool> done(Iterable<int> days) => {for (final n in days) ago(n): true};

  test('streaks follow the log and the schedule', () {
    expect(habitStreak({}, 'Daily', now), 0);
    expect(habitStreak(done([0, 1, 2]), 'Daily', now), 3);
    expect(habitStreak(done([1, 2]), 'Daily', now), 2, reason: 'today is not over');
    expect(habitStreak(done([2, 3]), 'Daily', now), 0, reason: 'missed yesterday');
    expect(habitStreak({...done([0, 2]), ago(1): false}, 'Daily', now), 2, reason: 'skip protects');
    // Wed 2, Mon 30, Fri 27; the days between are not due.
    expect(habitStreak(done([1, 3, 6]), 'Mon · Wed · Fri', now), 3);
    expect(habitStreak(done([1, 6]), 'Mon · Wed · Fri', now), 1);
    expect(habitStreak(done([2, 9, 16]), 'Weekly', now), 3);
    expect(habitStreak(done([2, 12]), 'Weekly', now), 1);
    expect(longestHabitStreak(done([0, 10, 11, 12]), 'Daily'), 3);
  });

  test('bars: one a day, the last 69', () {
    expect(habitBars({}, now), isEmpty);
    expect(habitBars(done([0, 2]), now), [1, 0, 1]);
    expect(habitBars(done([22]), now), hasLength(23));
    final long = habitBars(done([0, 200]), now);
    expect(long, hasLength(69));
    expect(long.last, 1);
    expect(long.first, 0);
  });

  ScheduledItem item(DateTime start, {int? task, int? event}) => ScheduledItem(
      title: 'x', start: start, end: start.add(const Duration(hours: 1)),
      color: Colors.red, meta: '', taskId: task, eventId: event);

  test('invites get the next empty spot, never in the past', () {
    final a = item(DateTime(2026, 12, 3, 14), event: 1);
    final b = item(DateTime(2026, 12, 3, 14, 30), event: 2);
    final later = item(DateTime(2026, 12, 3, 15, 30), task: 3);
    final items = [a, b, later];
    final m = suggestMove(detectConflicts(items).first, items, now)!;
    expect(m.item.eventId, 2);
    expect(m.start, DateTime(2026, 12, 3, 16, 45)); // after 16:30 and a gap

    final p = item(DateTime(2026, 11, 20, 9), event: 1), q = item(DateTime(2026, 11, 20, 9), event: 2);
    final past = suggestMove(detectConflicts([p, q]).first, [p, q], now)!;
    expect(past.start, DateTime(2026, 12, 3, 10, 15));

    final ro = [item(DateTime(2026, 12, 3, 14)), item(DateTime(2026, 12, 3, 14))];
    expect(suggestMove(detectConflicts(ro).first, ro, now), isNull);
  });
}
