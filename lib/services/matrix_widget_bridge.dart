import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/database.dart' show CalendarEvent, CustomList, CustomListItem, Habit, HabitLog, Task;
import '../data/providers/conflicts_provider.dart' show parseSlot;
import 'widget_io.dart';

const _cap = 300;

String widgetDayKey(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Everything the iOS and macOS widgets show. Shape mirrors `Board`
/// in ios/DtnWidget/WidgetActions.swift. [tasks] must be in display order.
Map<String, dynamic> buildWidgetBoard({
  required List<Task> tasks,
  required List<CalendarEvent> events,
  required List<String> quadNames,
  required List<Habit> habits,
  required List<HabitLog> weekLogs,
  required Map<String, dynamic> look,
  List<CustomList> lists = const [],
  List<CustomListItem> listItems = const [],
  Map<int, List<int>> habitBars = const {},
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
          if (t.dueDate case final d?) ...{
            'due': widgetDayKey(d),
            if (d.hour + d.minute > 0) 'min': d.hour * 60 + d.minute,
          },
        },
      for (final e in events.where((e) => near(e.eventDate)).take(_cap))
        // Apple events already have negative ids; keep them clear of ours.
        {'id': e.id > 0 ? -e.id : e.id - 1000000000, 'title': e.title, 'q': 0, 'done': false, 'due': widgetDayKey(e.eventDate!),
          if (e.isInvite) 'invite': true,
          if (parseSlot(e.timeSlot, today) case final s?) 'min': s.hour * 60 + s.minute},
    ],
    'counts': [for (var q = 1; q <= 4; q++) open.where((t) => t.quadrant == q).length],
    'doneCounts': [
      for (var q = 1; q <= 4; q++) tasks.where((t) => t.isDone && t.quadrant == q).length
    ],
    'names': quadNames,
    'days': days,
    'habits': [
      for (final h in habits)
        {
          'id': h.id,
          'emoji': h.emoji,
          'name': h.name,
          'label': h.frequencyLabel,
          'color': h.accentColorValue,
          'streak': h.streakLabel,
          'fill': h.weeklyFilledCount.clamp(0, 7),
          if (habitBars[h.id] case final b?) 'bars': b.length > 23 ? b.sublist(b.length - 23) : b,
          'done': h.lastCheckedDate != null && widgetDayKey(h.lastCheckedDate!) == widgetDayKey(now),
          'min': ?h.scheduledTime,
        },
    ],
    'habitDate': widgetDayKey(now),
    'habitDays': {for (final l in weekLogs) widgetDayKey(l.logDate)}.toList(),
    'look': look,
    'lists': [
      for (final l in lists.take(30))
        {
          'id': l.id,
          'title': l.title,
          'emoji': l.emoji,
          'items': [
            for (final i in listItems.where((i) => i.listId == l.id).take(40))
              {'id': i.id, 'title': i.content, 'done': i.isDone},
          ],
        },
    ],
  };
}

/// Feeds the iOS and macOS widgets and controls the Lock Screen Live Matrix.
class MatrixWidgetBridge {
  MatrixWidgetBridge._();

  static const _channel = MethodChannel('taskera/live_matrix');
  static const _kinds = [
    'MatrixWidget', 'TaskListWidget', 'QuickAddWidget', 'TodayWidget',
    'WeekWidget', 'MonthWidget', 'YearWidget', 'HabitsWidget', 'QuadWidget',
    'ChecklistWidget',
  ];
  static String? _last;

  static bool get supported => liveSupported || WidgetIO.isMac;

  /// Live Activities: iPhone and iPad only.
  static bool get liveSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static Future<void> update(Map<String, dynamic> board) async {
    if (!supported) return;
    final json = jsonEncode(board);
    if (json == _last) return;
    try {
      await WidgetIO.init();
      await WidgetIO.save('w_board', json);
      _last = json;
      if (WidgetIO.isMac) return await WidgetIO.reload(); // reloads them all
      for (final k in _kinds) {
        await WidgetIO.reload(iOSName: k);
      }
      await _channel.invokeMethod<void>('refresh');
    } catch (e) {
      debugPrint('[widgets] $e'); // best-effort; never break the app over it
    }
  }

  /// A widget changed the stored board, so the next update must be written.
  static void invalidate() => _last = null;

  static Future<bool> isLiveOn() async =>
      liveSupported && (await _channel.invokeMethod<bool>('isOn') ?? false);

  /// Returns whether Live Matrix is on afterwards. Throws [PlatformException]
  /// if iOS refuses (Live Activities off in Settings, or iOS below 16.2).
  static Future<bool> setLive(bool on) async {
    await _channel.invokeMethod<void>(on ? 'start' : 'stop');
    return isLiveOn();
  }
}
