import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/database.dart' show CalendarEvent;
import '../../data/providers/calendar_provider.dart';
import '../../data/providers/conflicts_provider.dart';
import '../../data/providers/tasks_provider.dart';
import '../../widgets/reminders_section.dart';
import '../../services/apple_calendar_service.dart';
import '../../services/sync_service.dart';
import '../../data/providers/database_provider.dart';
import '../../data/providers/integrations_provider.dart';
import '../../services/notification_service.dart';
import '../../routing/routes.dart';
import '../../theme/kaal_shape.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/kaal_sheet.dart';
import '../../services/activity_log_service.dart';
import '../../l10n/app_l10n.dart';
import '../../l10n/now.dart';
import 'package:intl/intl.dart' show DateFormat;

// ── Data ──────────────────────────────────────────────────────────────────────

class _Event {
  const _Event({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.color,
    this.isOverdue = false,
    this.isInvite  = false,
  });
  final int    id;
  final String title;
  final String subtitle;
  final Color  color;
  final bool   isOverdue;
  final bool   isInvite;
}

class _Slot {
  const _Slot({required this.time, required this.events});
  final String       time;
  final List<_Event> events;
}



// ── Screen ────────────────────────────────────────────────────────────────────

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  Timer? _autoSync;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(integrationsProvider.notifier).checkStatus();
    });
    // While the calendar is open, auto-sync every 5 minutes.
    _autoSync = Timer.periodic(const Duration(minutes: 5), (_) {
      if (mounted) _refresh();
    });
  }

  @override
  void dispose() {
    _autoSync?.cancel();
    super.dispose();
  }

  Future<void> _refresh() => Future.wait([
        ref.read(syncServiceProvider).syncAll(),
        ref.read(appleCalendarProvider.notifier).refresh(),
      ]);

  // Compute per-day dot map from real events for the current month.
  Map<int, List<Color>> _computeDots(List<CalendarEvent> events, DateTime month) {
    final map = <int, List<Color>>{};
    for (final e in events) {
      final d = e.eventDate;
      if (d == null || d.year != month.year || d.month != month.month) continue;
      map.putIfAbsent(d.day, () => []);
      final c = Color(e.colorValue);
      if (!map[d.day]!.contains(c)) map[d.day]!.add(c);
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final view = ref.watch(calendarViewProvider);
    void select(DateTime d) =>
        ref.read(calendarViewProvider.notifier).state = view.copyWith(day: d);
    final allEvents = ref.watch(calendarEventsProvider).valueOrNull ?? [];
    final selectedDate = DateUtils.dateOnly(view.day);
    final dots = _computeDots(allEvents, view.day);
    final now = DateTime.now();
    // Event titles per day, when expanded.
    final titles = <DateTime, List<CalendarEvent>>{};
    if (view.expanded) {
      for (final e in ref.watch(calendarViewEventsProvider)) {
        titles.putIfAbsent(DateUtils.dateOnly(e.eventDate ?? now), () => []).add(e);
      }
      for (final l in titles.values) {
        l.sort((a, b) => (parseSlot(a.timeSlot, now) ?? DateTime(2000))
            .compareTo(parseSlot(b.timeSlot, now) ?? DateTime(2000)));
      }
    }
    final grid = view.month
        ? _CalGrid(
            year: view.day.year, month: view.day.month,
            todayDay: view.day.year == now.year && view.day.month == now.month ? now.day : -1,
            selected: view.day.day,
            dots: dots,
            titles: titles,
            colors: colors,
            onTap: (d) => select(DateTime(view.day.year, view.day.month, d)),
          )
        : _WeekStrip(
            selected: selectedDate,
            today: now,
            allEvents: allEvents,
            titles: titles,
            colors: colors,
            onTap: select,
          );
    final dayEvents = ref.watch(calendarEventsForDayProvider(selectedDate));

    // Live scheduling-conflict count (tasks + events), shared with the
    // conflicts screen so the chip and the screen always agree.
    final conflictCount = ref.watch(conflictsProvider).length;

    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _WeekdayRow(colors: colors),
            if (!view.expanded) grid,
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                color: KaalColors.acc2,
                backgroundColor: const Color(0xFF1C1C1E),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(0, 6, 0, 16 + MediaQuery.paddingOf(context).bottom),
                  children: [
                    if (view.expanded) grid, // can be taller than the screen
                    _WeekInsightBanner(colors: colors),
                    SizedBox(height: 7),
                    _DayCard(
                      colors: colors,
                      selectedDate: selectedDate,
                      events: dayEvents,
                      conflictCount: conflictCount,
                    ),
                    SizedBox(height: 11),
                    RemindersSection(colors: colors),
                  ],
                ),
              ),
            ),
          ],
        ),
        Positioned(
          right: 16,
          bottom: 16 + MediaQuery.paddingOf(context).bottom,
          child: Semantics(button: true, label: trNow('Add'), child: GestureDetector(
            onTap: () => context.push(KaalRoutes.calAddSlot),
            child: Container(
              width: 42,
              height: 42,
              decoration: const BoxDecoration(
                color: KaalColors.acc,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0x8C000000), blurRadius: 12, offset: Offset(0, 4))],
              ),
              child: Icon(Icons.add, color: Colors.white, size: 24),
            ),
          )),
        ),
      ],
    );
  }
}

// ── Event titles in an expanded day cell ──────────────────────────────────────

class _CellEvents extends StatelessWidget {
  final List<CalendarEvent> events;
  final int rows;
  const _CellEvents({required this.events, required this.rows});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    final shown = events.length > rows ? rows - 1 : events.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final e in events.take(shown))
        Container(
          margin: const EdgeInsets.fromLTRB(1, 1, 1, 0),
          padding: const EdgeInsets.fromLTRB(3, 2, 2, 2),
          decoration: BoxDecoration(
            color: Color(e.colorValue).withAlpha(0x26),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(e.title, maxLines: 1, overflow: TextOverflow.clip, softWrap: false,
              style: TextStyle(fontFamily: t.fontFamily, fontSize: 8.5, color: t.colors.ink, height: 1.1)),
        ),
      if (events.length > shown)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text('+${events.length - shown}', textAlign: TextAlign.center,
              style: TextStyle(fontFamily: t.fontFamily, fontSize: 8.5, color: t.colors.ink3, height: 1)),
        ),
    ]);
  }
}

// ── Weekday headers ───────────────────────────────────────────────────────────

class _WeekdayRow extends StatelessWidget {
  final KaalColors colors;
  const _WeekdayRow({required this.colors});

  static List<String> get _labels => calendarWeekdayHeader;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 3),
      child: Row(
        children: [
          for (final d in _labels)
            Expanded(child: Text(d, textAlign: TextAlign.center,
                style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, color: colors.ink3, height: 1))),
        ],
      ),
    );
  }
}

// ── Week strip ────────────────────────────────────────────────────────────────

class _WeekStrip extends StatelessWidget {
  final DateTime selected;
  final DateTime today;
  final List<CalendarEvent> allEvents;
  final Map<DateTime, List<CalendarEvent>> titles;
  final KaalColors colors;
  final ValueChanged<DateTime> onTap;

  const _WeekStrip({
    required this.selected, required this.today,
    required this.allEvents, required this.titles, required this.colors, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final offset = selected.weekday % 7; // Sun=0, Mon=1 … Sat=6
    final sunday = selected.subtract(Duration(days: offset));

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: List.generate(7, (i) {
          final day        = DateTime(sunday.year, sunday.month, sunday.day + i);
          final isToday    = day.year == today.year && day.month == today.month && day.day == today.day;
          final isSelected = day.year == selected.year && day.month == selected.month && day.day == selected.day;
          final dayDots    = allEvents.where((e) {
            final d = e.eventDate;
            return d != null && d.year == day.year && d.month == day.month && d.day == day.day;
          }).map((e) => Color(e.colorValue)).toSet().take(3).toList();

          return Expanded(
            child: Semantics(button: true, child: GestureDetector(
              behavior: HitTestBehavior.opaque,
            onTap: () => onTap(day),
              child: Column(children: [
SizedBox(
                height: 28,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 24, height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isToday ? KaalColors.acc : (isSelected ? colors.surf3 : Colors.transparent),
                      ),
                      child: Center(
                        child: Text('${day.day}', style: TextStyle(
                          fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
                          fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                          color: isToday ? Colors.white : colors.ink,
                          height: 1,
                        )),
                      ),
                    ),
                    if (dayDots.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (int j = 0; j < dayDots.length; j++) ...[
                              Container(width: 3, height: 3, decoration: BoxDecoration(color: dayDots[j], shape: BoxShape.circle)),
                              if (j < dayDots.length - 1) SizedBox(width: 1),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
_CellEvents(events: titles[day] ?? const [], rows: 6),
]),
            )),
          );
        }),
      ),
    );
  }
}

// ── Calendar grid ─────────────────────────────────────────────────────────────

class _CalGrid extends StatelessWidget {
  final int year;
  final int month;
  final int todayDay;
  final int selected;
  final Map<int, List<Color>> dots;
  final Map<DateTime, List<CalendarEvent>> titles;
  final KaalColors colors;
  final ValueChanged<int> onTap;

  const _CalGrid({
    required this.year, required this.month, required this.todayDay,
    required this.selected, required this.dots, required this.titles,
    required this.colors, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final firstWeekday = DateTime(year, month, 1).weekday; // 1=Mon..7=Sun
    final offset       = firstWeekday % 7;                 // Sun=0,Mon=1..Sat=6
    final daysInMonth  = DateUtils.getDaysInMonth(year, month);
    final totalCells   = offset + daysInMonth;
    final rows         = (totalCells / 7).ceil();

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Column(
        children: [
          for (int r = 0; r < rows; r++)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (int c = 0; c < 7; c++)
                    Expanded(child: _DayCell(
                      day: r * 7 + c - offset + 1,
                      daysInMonth: daysInMonth,
                      isToday: (r * 7 + c - offset + 1) == todayDay,
                      isSelected: (r * 7 + c - offset + 1) == selected,
                      dots: dots[r * 7 + c - offset + 1] ?? [],
                      events: titles[DateTime(year, month, r * 7 + c - offset + 1)] ?? const [],
                      colors: colors,
                      onTap: onTap,
                    )),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  final int day;
  final int daysInMonth;
  final bool isToday;
  final bool isSelected;
  final List<Color> dots;
  final List<CalendarEvent> events;
  final KaalColors colors;
  final ValueChanged<int> onTap;

  const _DayCell({
    required this.day, required this.daysInMonth, required this.isToday,
    required this.isSelected, required this.dots, required this.colors,
    required this.events, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (day < 1 || day > daysInMonth) return SizedBox(height: 28);

    return Semantics(button: true, child: GestureDetector(
      behavior: HitTestBehavior.opaque,
            onTap: () => onTap(day),
      child: Column(children: [
SizedBox(
        height: 28,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 24, height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isToday ? KaalColors.acc : (isSelected ? colors.surf3 : Colors.transparent),
              ),
              child: Center(
                child: Text('$day', style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11,
                  fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                  color: isToday ? Colors.white : colors.ink,
                  height: 1,
                )),
              ),
            ),
            if (dots.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (int i = 0; i < dots.length.clamp(0, 3); i++) ...[
                      Container(width: 3, height: 3, decoration: BoxDecoration(color: dots[i], shape: BoxShape.circle)),
                      if (i < dots.length - 1) SizedBox(width: 1),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
_CellEvents(events: events, rows: 3),
]),
    ));
  }
}

// ── Week insight banner (on-device: conflicts + busy-day heuristics; no AI) ────

class _WeekInsightBanner extends ConsumerStatefulWidget {
  final KaalColors colors;
  const _WeekInsightBanner({required this.colors});

  @override
  ConsumerState<_WeekInsightBanner> createState() => _WeekInsightBannerState();
}

class _WeekInsightBannerState extends ConsumerState<_WeekInsightBanner> {
  bool _dismissed = false;

  static List<String> get _wd => weekdaysShort;

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = DateTime(d.year, d.month, d.day).difference(today).inDays;
    if (diff == 0) return trNow('Today');
    if (diff == 1) return trNow('Tomorrow');
    return _wd[d.weekday - 1];
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return const SizedBox.shrink();
    final colors = widget.colors;

    final conflicts = ref.watch(conflictsProvider);
    final tasks = ref.watch(allTasksProvider).value ?? [];
    final events = ref.watch(calendarEventsProvider).value ?? [];
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // Derive a real "this week" insight. Conflicts take priority, then the
    // busiest upcoming day; if the week is quiet, the banner hides itself.
    List<InlineSpan>? spans;
    var showMove = false;

    if (conflicts.isNotEmpty) {
      final c = conflicts.first;
      showMove = true;
      spans = [
        TextSpan(
            text:
                trNowN(conflicts.length, "{n} scheduling conflict this week — ", "{n} scheduling conflicts this week — ")),
        TextSpan(text: c.a.title, style: TextStyle(color: colors.textOrPlain(KaalColors.acc2))),
        TextSpan(text: trNow(" clashes with ")),
        TextSpan(text: c.b.title, style: TextStyle(color: colors.textOrPlain(KaalColors.acc2))),
        TextSpan(text: '. '),
        TextSpan(
            text: trNow(c.overlap ? 'Move one to resolve.' : 'Add a buffer between them.'),
            style: TextStyle(color: colors.ink3)),
      ];
    } else {
      var bestLoad = 0, bestTasks = 0, bestEvents = 0;
      DateTime? bestDay;
      for (var d = 0; d < 7; d++) {
        final day = today.add(Duration(days: d));
        final tCount = tasks
            .where((t) =>
                !t.isDone &&
                t.dueDate != null &&
                t.dueDate!.year == day.year &&
                t.dueDate!.month == day.month &&
                t.dueDate!.day == day.day)
            .length;
        final eCount = events.where((e) {
          final ed = e.eventDate ?? today;
          return ed.year == day.year && ed.month == day.month && ed.day == day.day;
        }).length;
        final load = tCount + eCount;
        if (load > bestLoad) {
          bestLoad = load;
          bestDay = day;
          bestTasks = tCount;
          bestEvents = eCount;
        }
      }
      if (bestDay != null && bestLoad >= 3) {
        final parts = <String>[
          if (bestTasks > 0) trNowN(bestTasks, "{n} task", "{n} tasks"),
          if (bestEvents > 0) trNowN(bestEvents, "{n} event", "{n} events"),
        ];
        spans = [
          TextSpan(text: trfNow("{_dayLabelbes} looks busy — ", {'_dayLabelbes': _dayLabel(bestDay)})),
          TextSpan(text: parts.join(' + '), style: TextStyle(color: colors.ink2)),
          TextSpan(text: trNow(". Consider shifting a Q2 task to a lighter day.")),
        ];
      }
    }

    if (spans == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11),
      child: Container(
        padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
        decoration: BoxDecoration(
          color: const Color(0x120A84FF),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(width: 0.5, color: const Color(0x400A84FF)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 12, height: 12,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: [Color(0xFF0A84FF), Color(0xFFBF5AF2)]),
                  ),
                ),
                SizedBox(width: 5),
                Text(trNow("This week"), style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, fontWeight: FontWeight.w700,
                  color: colors.textOrPlain(KaalColors.acc2), letterSpacing: 0.3, height: 1,
                )),
              ],
            ),
            SizedBox(height: 4),
            RichText(text: TextSpan(
              style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3, height: 1.5),
              children: spans,
            )),
            SizedBox(height: 7),
            Row(
              children: [
                if (showMove) ...[
                  Semantics(button: true, child: GestureDetector(
                    onTap: () => context.push(KaalRoutes.calConflicts),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(9, 3, 9, 3),
                      decoration: BoxDecoration(color: KaalColors.acc, borderRadius: BorderRadius.circular(6)),
                      child: Text(AppL10n.of(context).moveIt, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, fontWeight: FontWeight.w600, color: Colors.white, height: 1)),
                    ),
                  )),
                  SizedBox(width: 5),
                ],
                Semantics(button: true, child: GestureDetector(
                  onTap: () => setState(() => _dismissed = true),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(9, 3, 9, 3),
                    decoration: BoxDecoration(color: Colors.transparent, borderRadius: BorderRadius.circular(6), border: Border.all(width: 0.5, color: colors.bdr)),
                    child: Text(AppL10n.of(context).dismiss, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, fontWeight: FontWeight.w600, color: colors.ink3, height: 1)),
                  ),
                )),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Invites top to bottom in time order, joined by a line with a dot at each
/// end, as on Focus → Today's plan.
class _InviteTimeline extends StatelessWidget {
  final List<CalendarEvent> invites;
  final KaalColors colors;
  const _InviteTimeline({required this.invites, required this.colors});

  @override
  Widget build(BuildContext context) {
    final day = DateTime(2000);
    final sorted = [...invites]..sort((a, b) =>
        (parseSlot(a.timeSlot, day) ?? day).compareTo(parseSlot(b.timeSlot, day) ?? day));
    Widget line(Color c) => Container(width: 5, color: c.withAlpha(0x66));
    Widget dot(Color c) => Container(
        width: 11, height: 11,
        decoration: BoxDecoration(color: c.withAlpha(0x99), shape: BoxShape.circle));

    return Column(
      children: [
        for (var i = 0; i < sorted.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 11,
                  child: Column(
                    children: [
                      // The first and last dots mark the ends of the line.
                      if (i == 0) ...[const SizedBox(height: 6), dot(Color(sorted[i].colorValue))],
                      Expanded(child: line(Color(sorted[i].colorValue))),
                      if (i == sorted.length - 1) ...[dot(Color(sorted[i].colorValue)), const SizedBox(height: 10)],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.fromLTRB(8, 4, 2, 4),
                    decoration: BoxDecoration(
                      borderRadius: KaalShape.card,
                      border: Border.all(width: 0.5, color: Color(sorted[i].colorValue).withAlpha(0x66)),
                    ),
                    child: _EventBlock(
                      event: _Event(id: sorted[i].id, title: sorted[i].title,
                          subtitle: sorted[i].subtitle, color: Color(sorted[i].colorValue),
                          isOverdue: sorted[i].isOverdue, isInvite: true),
                      colors: colors,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ── DB → display model mapping ─────────────────────────────────────────────

List<_Slot> _rowsToSlots(List<CalendarEvent> rows) {
  // By time of day; "All day", "Morning"… first.
  final day = DateTime(2000);
  final map = <String, List<_Event>>{};
  for (final r in rows) {
    map.putIfAbsent(r.timeSlot, () => []).add(_Event(
      id: r.id,
      title: r.title,
      subtitle: r.subtitle,
      color: Color(r.colorValue),
      isOverdue: r.isOverdue,
      isInvite: r.isInvite,
    ));
  }
  final keys = map.keys.toList()
    ..sort((a, b) => (parseSlot(a, day) ?? day).compareTo(parseSlot(b, day) ?? day));
  return keys.map((k) => _Slot(time: k, events: map[k]!)).toList();
}

// ── Day detail card ───────────────────────────────────────────────────────────

class _DayCard extends ConsumerWidget {
  final KaalColors colors;
  final DateTime selectedDate;
  final List<CalendarEvent> events;
  final int conflictCount;

  const _DayCard({
    required this.colors,
    required this.selectedDate,
    required this.events,
    required this.conflictCount,
  });

  String get _formattedDate => DateFormat.MMMMEEEEd().format(selectedDate);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inviteEvents  = events.where((e) => e.isInvite).toList();
    final regularEvents = events.where((e) => !e.isInvite).toList();
    final slots = _rowsToSlots(regularEvents);
    final totalEvents = slots.fold(0, (s, sl) => s + sl.events.length) + inviteEvents.length;
    final invitesExpanded = ref.watch(calendarViewProvider.select((v) => v.invitesExpanded));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(width: 0.5, color: colors.bdr2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 9, 11, 7),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _formattedDate,
                          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, fontWeight: FontWeight.w700, color: colors.ink, height: 1)),
                        SizedBox(height: 1),
                        Text(
                          totalEvents == 0 ? trNow('No events') : trNowN(totalEvents, "{n} event", "{n} events"),
                          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, color: colors.ink3, height: 1)),
                      ],
                    ),
                  ),
                  if (conflictCount > 0)
                    Semantics(button: true, child: GestureDetector(
                      onTap: () => context.push(KaalRoutes.calConflicts),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(7, 3, 7, 3),
                        decoration: BoxDecoration(
                          color: const Color(0x1AFF453A),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(width: 0.5, color: const Color(0x40FF453A)),
                        ),
                        child: Text(trNowN(conflictCount, "⚠ {n} conflict", "⚠ {n} conflicts"),
                            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, fontWeight: FontWeight.w700, color: KaalTheme.of(context).colors.textOrPlain(Color(0xFFFF8080)), height: 1)),
                      ),
                    )),
                ],
              ),
            ),
            Container(height: 0.5, color: colors.bdr),
            if (inviteEvents.isNotEmpty) ...[
              Semantics(button: true, child: GestureDetector(
                onTap: () => ref.read(calendarViewProvider.notifier).state =
                    ref.read(calendarViewProvider).copyWith(invitesExpanded: !invitesExpanded),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Row(children: [
                    Icon(invitesExpanded ? Icons.expand_less : Icons.expand_more, size: 16, color: colors.ink3),
                    const SizedBox(width: 6),
                    Text(trfNow("Invites ({length})", {'length': inviteEvents.length}),
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily,
                            fontSize: 12, fontWeight: FontWeight.w600, color: colors.ink3, height: 1)),
                  ]),
                ),
              )),
              if (invitesExpanded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Column(
                    children: [
                      _InviteTimeline(invites: inviteEvents, colors: colors),
                    ],
                  ),
                ),
              Container(height: 0.5, color: colors.bdr),
            ],
            if (slots.isEmpty && inviteEvents.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                child: Text(AppL10n.of(context).nothingScheduled, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink3, height: 1)),
              )
            else if (slots.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Column(
                  children: [
                    for (int i = 0; i < slots.length; i++)
                      _SlotRow(slot: slots[i], isLast: i == slots.length - 1, colors: colors),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Reminders & Alarms card (entry to the reminders subscreen) ────────────────

class _SlotRow extends StatelessWidget {
  final _Slot slot;
  final bool isLast;
  final KaalColors colors;
  const _SlotRow({required this.slot, required this.isLast, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: isLast ? null : BoxDecoration(border: Border(bottom: BorderSide(width: 0.5, color: colors.bdr))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 32,
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(slot.time, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, color: colors.ink3, height: 1)),
            ),
          ),
          SizedBox(width: 8),
          Expanded(
            child: Column(
              children: [
                for (int i = 0; i < slot.events.length; i++) ...[
                  _EventBlock(event: slot.events[i], colors: colors),
                  if (i < slot.events.length - 1) SizedBox(height: 4),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EventBlock extends ConsumerWidget {
  final _Event event;
  final KaalColors colors;
  const _EventBlock({required this.event, required this.colors});

  void _showDetail(BuildContext ctx, WidgetRef ref) {
    showModalBottomSheet(
      isScrollControlled: true,
      context: ctx,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x8C000000),
      builder: (sheetCtx) => SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: KaalSheetSurface(
            borderRadius: BorderRadius.circular(16),
            child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surf,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(width: 0.5, color: colors.bdr),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(width: 3, height: 32, decoration: BoxDecoration(color: event.color, borderRadius: BorderRadius.circular(2))),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(event.title, style: TextStyle(fontFamily: KaalTheme.of(ctx).fontFamily, fontSize: 15, fontWeight: FontWeight.w700, color: colors.ink, height: 1.2)),
                        if (event.subtitle.isNotEmpty)
                          Text(event.subtitle, style: TextStyle(fontFamily: KaalTheme.of(ctx).fontFamily, fontSize: 11, color: colors.ink3, height: 1.3)),
                      ],
                    ),
                  ),
                ],
              ),
              // Apple Calendar events are read-only here.
              if (event.id < 0) ...[
                SizedBox(height: 12),
                Text(trNow("From Apple Calendar. Open the Calendar app to change it."),
                    style: TextStyle(fontFamily: KaalTheme.of(ctx).fontFamily, fontSize: 12, color: colors.ink3)),
              ] else ...[
              SizedBox(height: 16),
              Semantics(button: true, child: GestureDetector(
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  ctx.push('/cal/addslot/${event.id}');
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0x120A84FF),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(width: 0.5, color: const Color(0x330A84FF)),
                  ),
                  alignment: Alignment.center,
                  child: Text(AppL10n.of(ctx).editEvent, style: TextStyle(fontFamily: KaalTheme.of(ctx).fontFamily, fontSize: 13, fontWeight: FontWeight.w600, color: colors.textOrPlain(const Color(0xFF0A84FF)))),
                ),
              )),
              SizedBox(height: 8),
              Semantics(button: true, child: GestureDetector(
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  ref.read(appDatabaseProvider).calendarDao.deleteEvent(event.id);
                  ref.logActivity(trfNow("Calendar event \"{title}\" deleted", {'title': event.title}), type: 'calendar');
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(width: 0.5, color: const Color(0x40FF453A)),
                  ),
                  alignment: Alignment.center,
                  child: Text(AppL10n.of(ctx).deleteEvent, style: TextStyle(fontFamily: KaalTheme.of(ctx).fontFamily, fontSize: 13, fontWeight: FontWeight.w600, color: colors.textOrPlain(Color(0xFFFF8080)))),
                ),
              )),
              ],
            ],
          ),
        ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Semantics(button: true, child: GestureDetector(
      onTap: () => _showDetail(context, ref),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Container(
              // No colored edge line on any event (events or invites).
              padding: const EdgeInsets.fromLTRB(2, 4, 8, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(event.title,
                    style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, fontWeight: FontWeight.w600, color: colors.ink, height: 1)),
                  if (event.isOverdue) ...[
                    SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.fromLTRB(4, 1, 4, 1),
                      decoration: BoxDecoration(color: const Color(0x1AFF453A), borderRadius: BorderRadius.circular(3)),
                      child: Text(trNow("Q1 · Overdue"), style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, color: KaalTheme.of(context).colors.textOrPlain(Color(0xFFFF8080)), height: 1)),
                    ),
                  ] else if (event.subtitle.isNotEmpty) ...[
                    SizedBox(height: 2),
                    event.isInvite
                        ? RichText(text: TextSpan(
                            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, color: colors.ink3, height: 1),
                            children: [
                              TextSpan(text: '${event.subtitle} · '),
                              TextSpan(text: trNow("Invite"), style: TextStyle(color: colors.textOrPlain(KaalColors.q4))),
                            ],
                          ))
                        : Text(event.subtitle,
                            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, color: colors.ink3, height: 1)),
                  ],
                ],
              ),
            ),
          ),
          if (event.isInvite) ...[
            SizedBox(width: 4),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _InviteBtn(
                  label: trNow("Accept"),
                  bg: const Color(0x267FBA00), border: const Color(0x4D7FBA00), textColor: colors.successFg,
                  onTap: () async {
                    // Read before the await: accepting removes this widget.
                    final dao = ref.read(appDatabaseProvider).calendarDao;
                    final svc = ref.read(notificationServiceProvider);
                    ref.logActivity(trfNow("Calendar invite \"{title}\" accepted", {'title': event.title}), type: 'calendar');
                    await dao.acceptInvite(event.id);
                    // Schedule pre (15-min) + at-start notifications for the event.
                    final ev = await dao.getEvent(event.id);
                    if (ev != null) {
                      await svc.scheduleCalendarReminder(ev);
                      await svc.scheduleEventStart(ev);
                    }
                  },
                ),
                _InviteBtn(
                  label: trNow("Decline"),
                  bg: Colors.transparent, border: colors.bdr, textColor: colors.ink3,
                  onTap: () async {
                    final id = event.id;
                    await ref.read(appDatabaseProvider).calendarDao.deleteEvent(id);
                    ref.logActivity(trfNow("Calendar invite \"{title}\" declined", {'title': event.title}), type: 'calendar');
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    ));
  }
}

class _InviteBtn extends StatelessWidget {
  final String label;
  final Color bg;
  final Color border;
  final Color textColor;
  final VoidCallback onTap;
  const _InviteBtn({required this.label, required this.bg, required this.border, required this.textColor, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(button: true, child: GestureDetector(
      behavior: HitTestBehavior.opaque, // the padding is tappable too
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 3, 0, 3),
        child: Container(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(width: 0.5, color: border),
        ),
        child: Text(label, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: KaalTheme.of(context).colors.textOrPlain(textColor), height: 1)),
        ),
      ),
    ));
  }
}
