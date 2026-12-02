import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import '../data/database.dart' show CalendarEvent, Task;

const _cap = 300;

String widgetDayKey(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Everything the iOS matrix/calendar/year widgets show. Shape mirrors `Board`
/// in ios/DtnWidget/WidgetActions.swift. [tasks] must be in display order.
Map<String, dynamic> buildWidgetBoard({
  required List<Task> tasks,
  required List<CalendarEvent> events,
  required List<String> quadNames,
  required DateTime now,
}) {
  final today = DateTime(now.year, now.month, now.day);
  bool near(DateTime? d) => d != null && d.difference(today).inDays.abs() <= 92;
  final open = tasks.where((t) => !t.isDone && t.quadrant > 0).toList();
  // Done tasks: today's (struck through) and recent ones on the calendar.
  final done = tasks.where((t) =>
      t.isDone &&
      t.quadrant > 0 &&
      (near(t.dueDate) || (t.doneAt != null && !t.doneAt!.isBefore(today))));
  final days = <String, int>{};
  for (final t in tasks) {
    final d = t.doneAt;
    if (t.isDone && d != null && d.year == now.year) {
      days.update(widgetDayKey(d), (n) => n + 1, ifAbsent: () => 1);
    }
  }
  return {
    'tasks': [
      for (final t in [...open.take(_cap), ...done.take(_cap)])
        {
          'id': t.id,
          'title': t.title.length > 80 ? t.title.substring(0, 80) : t.title,
          'q': t.quadrant,
          'done': t.isDone,
          if (t.dueDate != null) 'due': widgetDayKey(t.dueDate!),
        },
      for (final e in events.where((e) => !e.isInvite && near(e.eventDate)).take(_cap))
        {'id': -e.id, 'title': e.title, 'q': 0, 'done': false, 'due': widgetDayKey(e.eventDate!)},
    ],
    'counts': [for (var q = 1; q <= 4; q++) open.where((t) => t.quadrant == q).length],
    'names': quadNames,
    'days': days,
    'missed': {
      for (final t in open)
        if (t.dueDate != null && t.dueDate!.isBefore(today) && t.dueDate!.year == now.year)
          widgetDayKey(t.dueDate!),
    }.toList(),
  };
}

/// Feeds the iOS widgets and controls the Lock Screen Live Matrix.
class MatrixWidgetBridge {
  MatrixWidgetBridge._();

  static const _channel = MethodChannel('taskera/live_matrix');
  static const _kinds = [
    'MatrixWidget', 'TaskListWidget', 'QuickAddWidget', 'TodayWidget',
    'WeekWidget', 'MonthWidget', 'YearWidget',
  ];
  static String? _last;

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static Future<void> update(Map<String, dynamic> board) async {
    if (!supported) return;
    final json = jsonEncode(board);
    if (json == _last) return;
    try {
      await HomeWidget.setAppGroupId('group.com.port443.kaal');
      await HomeWidget.saveWidgetData<String>('w_board', json);
      _last = json;
      for (final k in _kinds) {
        await HomeWidget.updateWidget(iOSName: k);
      }
      await _channel.invokeMethod<void>('refresh');
    } catch (e) {
      debugPrint('[widgets] $e'); // best-effort; never break the app over it
    }
  }

  /// A widget changed the stored board, so the next update must be written.
  static void invalidate() => _last = null;

  static Future<bool> isLiveOn() async =>
      supported && (await _channel.invokeMethod<bool>('isOn') ?? false);

  /// Returns whether Live Matrix is on afterwards. Throws [PlatformException]
  /// if iOS refuses (Live Activities off in Settings, or iOS below 16.2).
  static Future<bool> setLive(bool on) async {
    await _channel.invokeMethod<void>(on ? 'start' : 'stop');
    return isLiveOn();
  }
}
