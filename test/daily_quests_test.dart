import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/data/database.dart';
import 'package:kaal_app/domain/quests/daily_quests.dart';

final now = DateTime(2026, 12, 8, 14);

Task task(int id, int q, {DateTime? due, DateTime? doneAt, int sort = 0, int? mins}) => Task(
    id: id, title: 't$id', quadrant: q, dueDate: due, isOverdue: false, hasAi: false,
    hasPomodoro: false, isDone: doneAt != null, doneAt: doneAt, sortOrder: sort,
    createdAt: DateTime(2026), totalFocusSeconds: 0, timeAllocatedMin: mins);

Habit habit(int id, {int? at, DateTime? checked}) => Habit(
    id: id, emoji: '💧', name: 'h$id', frequencyLabel: 'Daily', quadrant: 2, streakLabel: '',
    streakColorValue: 0, accentColorValue: 0xFF00A4EF, weeklyFilledCount: 0,
    lastCheckedDate: checked, scheduledTime: at, createdAt: DateTime(2026));

List<Quest> build({List<Task> tasks = const [], List<Habit> habits = const [],
        Set<int> goals = const {}, int focus = 0}) =>
    buildDailyQuests(now: now, tasks: tasks, habits: habits, goalTaskIds: goals, focusSecondsToday: focus);

void main() {
  test('no tasks or habits means no quests', () => expect(build(), isEmpty));

  test('Q2 quest picks the earliest due Q2 task and pays its XP', () {
    final qs = build(tasks: [task(1, 2), task(2, 2, due: DateTime(2026, 12, 9), mins: 40), task(3, 1, due: DateTime(2026, 12, 1))]);
    final q = qs.first;
    expect(q.kind, QuestKind.q2Task);
    expect(q.taskId, 2);
    expect(q.minutes, 40);
    expect(q.xp, 15);
    expect(q.done, isFalse);
  });

  test('completing the quest task today keeps the same quest, now done', () {
    final before = build(tasks: [task(1, 2, sort: 0), task(2, 2, sort: 1)]);
    final after  = build(tasks: [task(1, 2, sort: 0, doneAt: now), task(2, 2, sort: 1)]);
    expect(after.first.taskId, before.first.taskId);
    expect(after.first.done, isTrue);
  });

  test('tasks finished before today are not candidates', () {
    final qs = build(tasks: [task(1, 2, doneAt: DateTime(2026, 12, 7)), task(2, 2)]);
    expect(qs.first.taskId, 2);
  });

  test('habit quest takes the earliest scheduled habit; done when checked today', () {
    final qs = build(habits: [habit(1, at: 600), habit(2, at: 420, checked: now)]);
    final h = qs.firstWhere((q) => q.kind == QuestKind.habit);
    expect(h.habitId, 2);
    expect(h.done, isTrue);
    expect(build(habits: [habit(2, checked: DateTime(2026, 12, 7))])
        .firstWhere((q) => q.kind == QuestKind.habit).done, isFalse);
  });

  test('focus quest tracks minutes toward 25', () {
    final f = build(tasks: [task(1, 2)], focus: 15 * 60).firstWhere((q) => q.kind == QuestKind.focus);
    expect(f.progress, closeTo(0.6, 1e-9));
    expect(f.xp, 25);
    expect(build(tasks: [task(1, 2)], focus: 30 * 60).firstWhere((q) => q.kind == QuestKind.focus).done, isTrue);
  });

  test('goal quest uses a linked task other than the Q2 pick', () {
    final qs = build(tasks: [task(1, 2), task(2, 1)], goals: {1, 2});
    expect(qs.map((q) => q.kind), [QuestKind.q2Task, QuestKind.focus, QuestKind.goalTask]);
    expect(qs.last.taskId, 2);
    expect(qs.last.xp, 10);
  });

  test('same inputs give the same quests', () {
    List<Object?> sig(List<Quest> qs) => [for (final q in qs) (q.kind, q.taskId, q.habitId, q.xp)];
    final tasks = [task(3, 2), task(1, 4), task(2, 2)];
    expect(sig(build(tasks: tasks, habits: [habit(1)], goals: {1})),
        sig(build(tasks: tasks.reversed.toList(), habits: [habit(1)], goals: {1})));
  });
}
