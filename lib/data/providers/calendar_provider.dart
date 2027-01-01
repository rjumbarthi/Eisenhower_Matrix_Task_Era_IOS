import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../services/apple_calendar_service.dart';
import '../database.dart';
import 'database_provider.dart';

final _storedEventsProvider = StreamProvider<List<CalendarEvent>>((ref) {
  return ref.watch(appDatabaseProvider).calendarDao.watchAll();
});

/// All calendar events: TaskEra's own, then Apple Calendar's (read-only, id < 0).
final calendarEventsProvider = Provider<AsyncValue<List<CalendarEvent>>>((ref) {
  final apple = ref.watch(appleCalendarProvider.select((s) => s.events));
  return ref.watch(_storedEventsProvider).whenData((own) => [...own, ...apple]);
});

/// All events, with client-side filter for a given date (yyyy-mm-dd string key).
final calendarEventsForDayProvider =
    Provider.family<List<CalendarEvent>, DateTime>((ref, date) {
  final all = ref.watch(calendarEventsProvider).valueOrNull ?? [];
  return all.where((e) {
    if (e.eventDate == null) {
      // Events without a date show on today only.
      final now = DateTime.now();
      return date.year == now.year && date.month == now.month && date.day == now.day;
    }
    return e.eventDate!.year == date.year &&
        e.eventDate!.month == date.month &&
        e.eventDate!.day == date.day;
  }).toList();
});

/// What the Calendar tab is showing; shared by its header and its body.
class CalendarView {
  const CalendarView({required this.day, this.month = false, this.expanded = false, this.invitesExpanded = true});
  final DateTime day;   // selected day; its month or week is on screen
  final bool month;     // month grid, else week strip
  final bool expanded;  // event titles inside the day cells
  final bool invitesExpanded; // invite section expanded in day card

  CalendarView copyWith({DateTime? day, bool? month, bool? expanded, bool? invitesExpanded}) => CalendarView(
      day: day ?? this.day, month: month ?? this.month, expanded: expanded ?? this.expanded,
      invitesExpanded: invitesExpanded ?? this.invitesExpanded);

  /// One month or week on. The 31st becomes the target month's last day.
  CalendarView step(int n) {
    if (!month) return copyWith(day: DateTime(day.year, day.month, day.day + 7 * n));
    final last = DateTime(day.year, day.month + n + 1, 0);
    return copyWith(
        day: DateTime(last.year, last.month, day.day < last.day ? day.day : last.day));
  }

  /// First day on screen, and the day after the last. Weeks start on Sunday.
  (DateTime, DateTime) get range {
    if (month) return (DateTime(day.year, day.month), DateTime(day.year, day.month + 1));
    final sunday = day.day - day.weekday % 7;
    return (DateTime(day.year, day.month, sunday), DateTime(day.year, day.month, sunday + 7));
  }
}

final calendarViewProvider =
    StateProvider<CalendarView>((_) => CalendarView(day: DateTime.now()));

/// Events in the month or week on screen. Undated events count as today.
final calendarViewEventsProvider = Provider<List<CalendarEvent>>((ref) {
  final (from, to) = ref.watch(calendarViewProvider.select((v) => v.range));
  final now = DateTime.now();
  return [
    for (final e in ref.watch(calendarEventsProvider).valueOrNull ?? const <CalendarEvent>[])
      if (!(e.eventDate ?? now).isBefore(from) && (e.eventDate ?? now).isBefore(to)) e,
  ];
});
