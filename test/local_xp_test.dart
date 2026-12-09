import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/data/database.dart';
import 'package:kaal_app/domain/progression/local_xp.dart';

final d1 = DateTime(2026, 12, 1, 9), d2 = DateTime(2026, 12, 2, 9);

Task task(int id, int q, DateTime? doneAt) => Task(
    id: id, title: 't$id', quadrant: q, isOverdue: false, hasAi: false, hasPomodoro: false,
    isDone: doneAt != null, doneAt: doneAt, sortOrder: 0, createdAt: DateTime(2026), totalFocusSeconds: 0);
HabitLog log(int id, DateTime at, {bool skipped = false}) =>
    HabitLog(id: id, habitId: 1, logDate: at, isSkipped: skipped);
FocusSession focus(int id, DateTime at, int mins) => FocusSession(
    id: id, taskId: 1, quadrant: 2, startedAt: at, durationSeconds: mins * 60, completed: true);
Goal goal(int id, double pct) => Goal(
    id: id, emoji: '', emojiBg: '', title: 'g', subtitle: '', progressPct: pct, accentColorValue: 0,
    barColorValue: 0, borderColorValue: 0, linkedLabel: '', linkType: '', dotColorValue: 0,
    createdAt: DateTime(2026), milestones: '');

Map<String, int> xp({List<Task> t = const [], List<HabitLog> h = const [],
        List<FocusSession> f = const [], List<Goal> g = const []}) =>
    computeLocalSkillXp(tasks: t, habitLogs: h, focusSessions: f, goals: g);

void main() {
  test('nothing done, no XP', () => expect(xp(), isEmpty));

  test('tasks pay by quadrant: Q2 is planning, others execution; open tasks pay nothing', () {
    expect(xp(t: [task(1, 2, d1), task(2, 1, d1), task(3, 4, d1), task(4, 2, null)]),
        {'planning': 15, 'execution': 12});
  });

  test('task cap is 200 per day, and resets the next day', () {
    final many = [for (var i = 0; i < 20; i++) task(i, 2, d1)]; // 300 uncapped
    expect(xp(t: many)['planning'], 200);
    expect(xp(t: [...many, task(99, 2, d2)])['planning'], 215);
  });

  test('habit check-ins 10 each, skipped ones free, capped at 150 a day', () {
    expect(xp(h: [log(1, d1), log(2, d1, skipped: true)]), {'consistency': 10});
    expect(xp(h: [for (var i = 0; i < 20; i++) log(i, d1)])['consistency'], 150);
  });

  test('focus pays a minute each, at most 60 per session and 240 a day', () {
    expect(xp(f: [focus(1, d1, 25)]), {'focus': 25});
    expect(xp(f: [focus(1, d1, 90)]), {'focus': 60});
    expect(xp(f: [for (var i = 0; i < 6; i++) focus(i, d1, 60)])['focus'], 240);
  });

  test('finished goals pay 100 each', () {
    expect(xp(g: [goal(1, 1.0), goal(2, 0.5)]), {'achievement': 100});
  });
}
