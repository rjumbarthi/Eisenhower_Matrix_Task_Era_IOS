import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/data/database.dart';
import 'package:kaal_app/services/apple_calendar_service.dart';

final now = DateTime(2026, 12, 3, 12);

CalendarEvent ev(String title, String slot, DateTime day) => CalendarEvent(
    id: 1, title: title, subtitle: '', timeSlot: slot, colorValue: 0, isOverdue: false,
    isInvite: false, eventDate: day, createdAt: now);

Map<String, Object> apple(DateTime s, DateTime e, {bool allDay = false}) => {
      'id': 'x', 'title': 't', 'calendar': 'Home', 'color': 0xFF112233,
      'start': s.millisecondsSinceEpoch, 'end': e.millisecondsSinceEpoch, 'allDay': allDay,
    };

void main() {
  test('apple events: negative ids, one row per day, midnight end excluded', () {
    final timed = appleEventRows([apple(DateTime(2026, 12, 3, 9, 30), DateTime(2026, 12, 4))]);
    expect(timed.single.timeSlot, '9:30 AM');
    expect(timed.single.id, isNegative);
    final trip = appleEventRows(
        [apple(DateTime(2026, 12, 3), DateTime(2026, 12, 5, 23, 59, 59), allDay: true)]);
    expect(trip.map((e) => e.eventDate!.day), [3, 4, 5]);
    expect(trip.map((e) => e.id).toSet().length, 3);
    expect(trip.every((e) => e.timeSlot == 'All day' && !e.isInvite), isTrue);
  });

  test('mirror: writes new, skips unchanged, rewrites edits, deletes only its own', () {
    final day = DateTime(2026, 12, 4);
    final first = planAppleMirror(events: {'a': ev('A', '2 PM', day)}, seen: {}, now: now);
    expect(first.upserts.single['start'], DateTime(2026, 12, 4, 14).millisecondsSinceEpoch);
    expect(first.upserts.single['allDay'], false);

    final same = planAppleMirror(events: {'a': ev('A', '2 PM', day)}, seen: first.seen, now: now);
    expect(same.upserts, isEmpty);
    expect(same.deletes, isEmpty);

    final edited = planAppleMirror(events: {'a': ev('B', 'Morning', day)}, seen: first.seen, now: now);
    expect(edited.upserts.single['allDay'], true);

    final gone = planAppleMirror(events: {}, seen: first.seen, now: now);
    expect(gone.deletes, ['a']);
    expect(gone.seen, isEmpty);
  });

  test('mirror: an old event is not added, and aging does not delete one', () {
    final old = {'a': ev('A', '2 PM', DateTime(2026, 9, 1))};
    expect(planAppleMirror(events: old, seen: {}, now: now).upserts, isEmpty);
    final written = planAppleMirror(events: old, seen: {}, now: DateTime(2026, 9, 1));
    final later = planAppleMirror(events: old, seen: written.seen, now: now);
    expect(later.upserts, isEmpty);
    expect(later.deletes, isEmpty);
  });
}
