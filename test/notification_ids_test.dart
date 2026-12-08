import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/services/notification_service.dart';

void main() {
  test('rescheduleAll never owns user reminders, snoozes, DTN or invite starts', () {
    for (final id in [6000, 7000, 9000, 9499, 9500, 9999, eventStartNotifId(1), 4100, 4199]) {
      expect(isBulkScheduledNotifId(id), isFalse, reason: 'id $id must survive rescheduleAll');
    }
  });

  test('rescheduleAll owns its fixed, banded and legacy ids', () {
    final owned = [
      1000, 1050, 2001, 3000, 3001, 5000,
      taskDueNotifId(5), habitCheckInNotifId(5), goalWarn7dNotifId(5),
      goalWarn1dNotifId(5), eventPreNotifId(5),
      1105, 2105, 3105, 3205, 4005, // legacy % 100 slots
    ];
    for (final id in owned) {
      expect(isBulkScheduledNotifId(id), isTrue, reason: 'id $id');
    }
  });

  test('entities 5 and 105 no longer share an alarm', () {
    expect(taskDueNotifId(5), isNot(taskDueNotifId(105)));
    final bands = {
      taskDueNotifId(7), habitCheckInNotifId(7), goalWarn7dNotifId(7),
      goalWarn1dNotifId(7), eventPreNotifId(7), eventStartNotifId(7),
    };
    expect(bands.length, 6);
  });
}
