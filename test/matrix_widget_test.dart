import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/data/database.dart';
import 'package:kaal_app/services/matrix_widget_bridge.dart';

Task task(int id, int q, {DateTime? due, DateTime? doneAt}) => Task(
    id: id, title: 't$id', quadrant: q, dueDate: due, isOverdue: false, hasAi: false,
    hasPomodoro: false, isDone: doneAt != null, doneAt: doneAt, sortOrder: 0,
    createdAt: DateTime(2026), totalFocusSeconds: 0);

void main() {
  test('board matches what the Swift widgets decode', () {
    final now = DateTime(2026, 2, 26, 18);
    final b = buildWidgetBoard(
      now: now,
      quadNames: const ['a', 'b', 'c', 'd'],
      look: const {'theme': 1, 'font': 'Caveat Brush', 'accent': 0xFF0A84FF},
      habits: [
        Habit(id: 7, emoji: 'e', name: 'Gym', frequencyLabel: 'Daily', quadrant: 2, streakLabel: '', streakColorValue: 0,
            accentColorValue: 1, weeklyFilledCount: 3, lastCheckedDate: now, scheduledTime: 420, createdAt: now),
      ],
      weekLogs: [HabitLog(id: 1, habitId: 7, logDate: DateTime(2026, 2, 26), isSkipped: false)],
      lists: [CustomList(id: 5, title: 'Shop', emoji: 'x', createdAt: now)],
      listItems: [
        const CustomListItem(id: 8, listId: 5, content: 'Milk', isDone: true, sortOrder: 0),
        const CustomListItem(id: 9, listId: 6, content: 'other', isDone: false, sortOrder: 0),
      ],
      events: [
        CalendarEvent(id: 9, title: 'mtg', subtitle: '', timeSlot: '9 AM', colorValue: 0,
            isOverdue: false, isInvite: true, eventDate: DateTime(2026, 2, 27), createdAt: now),
      ],
      tasks: [
        task(1, 1, due: DateTime(2026, 2, 26, 9)),
        task(2, 2, due: DateTime(2026, 2, 20)), // overdue
        task(3, 1, doneAt: now),
        task(4, 1, doneAt: DateTime(2025, 12, 31)), // last year, no due date
        task(5, 0), // inbox
      ],
    );
    expect([for (final t in b['tasks'] as List) t['id']], [1, 2, 3, -9]);
    expect((b['tasks'] as List).first,
        {'id': 1, 'title': 't1', 'q': 1, 'done': false, 'due': '2026-02-26', 'min': 540});
    expect((b['tasks'] as List).last['min'], 540);
    expect((b['tasks'] as List).last['invite'], true);
    expect(b['habits'], [
      {'id': 7, 'emoji': 'e', 'name': 'Gym', 'label': 'Daily', 'color': 1, 'streak': '', 'fill': 3, 'done': true, 'min': 420}
    ]);
    expect(b['habitDays'], ['2026-02-26']);
    expect(b['doneCounts'], [2, 0, 0, 0]);
    expect(b['counts'], [1, 1, 0, 0]);
    expect(b['days'], {'2026-02-26': 1});
    expect(b.keys.toSet(), {'tasks', 'counts', 'doneCounts', 'names', 'days', 'habits', 'habitDate', 'habitDays', 'look', 'lists'});
    expect(b['lists'], [
      {'id': 5, 'title': 'Shop', 'emoji': 'x', 'items': [{'id': 8, 'title': 'Milk', 'done': true}]}
    ]);
  });
}
