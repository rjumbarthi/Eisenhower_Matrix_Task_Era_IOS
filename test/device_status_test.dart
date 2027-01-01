import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/services/device_status.dart';

void main() {
  test('the first check reports no changes', () {
    expect(statusChanges(null, (notificationsOn: false, widgets: ['A'])), isEmpty);
  });

  test('turning notifications off and swapping widgets is reported', () {
    final events = statusChanges(
      (notificationsOn: true, widgets: ['A', 'A', 'B']),
      (notificationsOn: false, widgets: ['A', 'C']),
    );
    expect(events['notifications_changed'], {'on': false});
    expect(events['widgets_changed'], {
      'added': ['C'],
      'removed': ['A', 'B'],
    });
  });

  test('an unreadable state is not a change', () {
    expect(
        statusChanges((notificationsOn: true, widgets: ['A']),
            (notificationsOn: null, widgets: null)),
        isEmpty);
  });
}
