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
      events: [
        CalendarEvent(id: 9, title: 'mtg', subtitle: '', timeSlot: '9 AM', colorValue: 0,
            isOverdue: false, isInvite: false, eventDate: DateTime(2026, 2, 27), createdAt: now),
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
        {'id': 1, 'title': 't1', 'q': 1, 'done': false, 'due': '2026-02-26'});
    expect(b['counts'], [1, 1, 0, 0]);
    expect(b['days'], {'2026-02-26': 1});
    expect(b['missed'], ['2026-02-20']);
    expect(b.keys.toSet(), {'tasks', 'counts', 'names', 'days', 'missed'});
  });
}
