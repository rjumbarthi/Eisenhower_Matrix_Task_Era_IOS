import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/database.dart';
import '../data/providers/conflicts_provider.dart' show fmtTime, parseSlot;
import '../data/providers/database_provider.dart';
import '../settings/prefs_provider.dart';

/// Days before today that are read from, and first written to, Apple Calendar.
const _pastDays = 31;
const _futureDays = 92;

bool get appleCalendarSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS);

/// Apple events as read-only calendar rows, one per day they cover. Ids are
/// negative, so they can never be mistaken for a stored event.
List<CalendarEvent> appleEventRows(List<Map<dynamic, dynamic>> raw) {
  final out = <CalendarEvent>[];
  for (final e in raw) {
    final start = DateTime.fromMillisecondsSinceEpoch(e['start'] as int);
    final end = DateTime.fromMillisecondsSinceEpoch(e['end'] as int);
    final allDay = e['allDay'] as bool;
    var day = DateTime(start.year, start.month, start.day);
    // An event ending at midnight does not cover the next day.
    final last = end.isAfter(start) ? end.subtract(const Duration(milliseconds: 1)) : start;
    for (var n = 0; n <= _pastDays && !day.isAfter(last); n++) {
      out.add(CalendarEvent(
        id: _negativeId('${e['id']}|${day.millisecondsSinceEpoch}|${e['start']}'),
        title: e['title'] as String,
        subtitle: e['calendar'] as String,
        timeSlot: allDay || n > 0 ? 'All day' : fmtTime(start),
        colorValue: e['color'] as int,
        isOverdue: false,
        isInvite: false,
        eventDate: day,
        createdAt: start,
      ));
      day = DateTime(day.year, day.month, day.day + 1);
    }
  }
  return out;
}

// FNV-1a: stable across launches, unlike String.hashCode.
int _negativeId(String s) {
  var h = 0x811c9dc5;
  for (final b in utf8.encode(s)) {
    h = ((h ^ b) * 0x01000193) & 0xFFFFFFFF;
  }
  return -1 - (h & 0x3FFFFFFF);
}

/// What to write to the TaskEra calendar. [events] maps a device-independent
/// key to every dated TaskEra event; [seen] is what was written before
/// (key → content). Unchanged events are left alone, so an edit or delete made
/// in Apple Calendar stays until the event changes in TaskEra. Only keys this
/// device wrote are ever deleted.
({List<Map<String, Object?>> upserts, List<String> deletes, Map<String, String> seen}) planAppleMirror({
  required Map<String, CalendarEvent> events,
  required Map<String, String> seen,
  required DateTime now,
}) {
  final oldest = DateTime(now.year, now.month, now.day - _pastDays);
  final upserts = <Map<String, Object?>>[];
  final next = <String, String>{};
  events.forEach((key, e) {
    final day = e.eventDate!;
    final start = parseSlot(e.timeSlot, day);
    final from = start ?? DateTime(day.year, day.month, day.day);
    final item = <String, Object?>{
      'key': key,
      'title': e.title,
      'notes': e.subtitle,
      'allDay': start == null,
      'start': from.millisecondsSinceEpoch,
      // TaskEra events have no end; an hour, as in conflict detection.
      'end': from.add(const Duration(hours: 1)).millisecondsSinceEpoch,
    };
    final content = jsonEncode(item);
    if (seen[key] == content) {
      next[key] = content;
    } else if (seen.containsKey(key) || !day.isBefore(oldest)) {
      upserts.add(item);
      next[key] = content;
    }
  });
  return (
    upserts: upserts,
    deletes: [for (final k in seen.keys) if (!events.containsKey(k)) k],
    seen: next,
  );
}

class AppleCalendarState {
  const AppleCalendarState({this.enabled = false, this.events = const [], this.error});
  final bool enabled;
  final List<CalendarEvent> events;
  final String? error;
}

class AppleCalendarNotifier extends StateNotifier<AppleCalendarState> {
  AppleCalendarNotifier(this._db, this._prefs)
      : super(AppleCalendarState(
            enabled: appleCalendarSupported && (_prefs.getBool(_kOn) ?? false))) {
    if (!appleCalendarSupported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') _soon();
    });
    _edits = _db.calendarDao.watchAll().listen((_) => _soon());
  }

  static const _kOn = 'kaal.appleCalendar';
  static const _kSeen = 'kaal.appleCalendar.seen';
  static const _channel = MethodChannel('taskera/apple_calendar');

  final AppDatabase _db;
  final SharedPreferences _prefs;
  StreamSubscription<void>? _edits;
  Timer? _debounce;
  Future<void>? _running;
  bool _again = false;

  void _soon() {
    if (!state.enabled) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), refresh);
  }

  /// Asks for access. Returns false if the user refused.
  Future<bool> connect() async {
    if (!(await _channel.invokeMethod<bool>('request') ?? false)) return false;
    await _prefs.setBool(_kOn, true);
    state = const AppleCalendarState(enabled: true);
    await refresh();
    return true;
  }

  /// Stops syncing. Events already in the TaskEra calendar stay there.
  Future<void> disconnect() async {
    _debounce?.cancel();
    await _prefs.setBool(_kOn, false);
    state = const AppleCalendarState();
  }

  /// Overlapping calls share one run plus one follow-up.
  Future<void> refresh() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    do {
      _again = false;
      if (!state.enabled) return;
      try {
        await _mirror();
        final now = DateTime.now();
        final raw = await _channel.invokeListMethod<Map<dynamic, dynamic>>('fetch', {
          'from': DateTime(now.year, now.month, now.day - _pastDays).millisecondsSinceEpoch,
          'to': DateTime(now.year, now.month, now.day + _futureDays).millisecondsSinceEpoch,
        });
        if (!mounted || !state.enabled) return;
        state = AppleCalendarState(enabled: true, events: appleEventRows(raw ?? const []));
      } on PlatformException catch (e) {
        if (!mounted || !state.enabled) return;
        // Access withdrawn: stop showing events we may no longer read.
        state = AppleCalendarState(
            enabled: true, events: e.code == 'denied' ? const [] : state.events, error: e.message);
      }
    } while (_again);
  }

  Future<void> _mirror() async {
    final existed = await _channel.invokeMethod<bool>('prepare') ?? false;
    final seen = existed
        ? Map<String, String>.from(jsonDecode(_prefs.getString(_kSeen) ?? '{}') as Map)
        : <String, String>{}; // calendar is new: write everything again
    // The sync uid is the same on all the user's devices; the row id is not.
    final uids = {
      for (final r in await _db
          .customSelect("SELECT local_id, uid FROM sync_meta WHERE kind = 'calendar_events' "
              'AND local_id IS NOT NULL AND uid IS NOT NULL')
          .get())
        r.read<int>('local_id'): r.read<String>('uid'),
    };
    final events = {
      for (final e in await _db.calendarDao.watchAll().first)
        if (e.eventDate != null && !e.isInvite)
          if (uids[e.id] case final uid?) uid: e,
    };
    final plan = planAppleMirror(events: events, seen: seen, now: DateTime.now());
    if (plan.upserts.isNotEmpty || plan.deletes.isNotEmpty) {
      await _channel.invokeMethod<void>('apply', {'upserts': plan.upserts, 'deletes': plan.deletes});
    }
    await _prefs.setString(_kSeen, jsonEncode(plan.seen));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _edits?.cancel();
    super.dispose();
  }
}

final appleCalendarProvider =
    StateNotifierProvider<AppleCalendarNotifier, AppleCalendarState>((ref) =>
        AppleCalendarNotifier(
            ref.watch(appDatabaseProvider), ref.watch(sharedPreferencesProvider))
          ..refresh());
