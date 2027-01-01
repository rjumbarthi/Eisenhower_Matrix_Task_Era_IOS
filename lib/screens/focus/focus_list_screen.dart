import 'package:flutter/material.dart';
import '../../l10n/now.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../data/database.dart' show Task, Habit, CalendarEvent;
import '../../data/habit_math.dart';
import '../../data/providers/calendar_provider.dart';
import '../../data/providers/database_provider.dart';
import '../../data/providers/habits_provider.dart';
import '../../data/providers/tasks_provider.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_shape.dart';
import '../../theme/kaal_theme.dart';
import '../../l10n/app_l10n.dart';
import '../../widgets/habit_bars.dart';
import '../../widgets/add_back_button.dart';
import '../../widgets/swipe_nav.dart';

enum FocusFilter { today, active, done, overdue }

class FocusListScreen extends ConsumerStatefulWidget {
  final FocusFilter initialFilter;
  const FocusListScreen({super.key, this.initialFilter = FocusFilter.today});

  @override
  ConsumerState<FocusListScreen> createState() => _FocusListScreenState();
}

class _FocusListScreenState extends ConsumerState<FocusListScreen> {
  late FocusFilter _filter;

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
  }

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;

    // Merge all active quadrant tasks
    final q1 = ref.watch(quadrantTasksProvider(1)).valueOrNull ?? [];
    final q2 = ref.watch(quadrantTasksProvider(2)).valueOrNull ?? [];
    final q3 = ref.watch(quadrantTasksProvider(3)).valueOrNull ?? [];
    final q4 = ref.watch(quadrantTasksProvider(4)).valueOrNull ?? [];
    final doneTasks = ref.watch(doneTasksProvider).valueOrNull ?? [];

    final allActive = [...q1, ...q2, ...q3, ...q4];
    allActive.sort((a, b) => (b.urgencyScore ?? 0).compareTo(a.urgencyScore ?? 0));
    doneTasks.sort((a, b) => (b.urgencyScore ?? 0).compareTo(a.urgencyScore ?? 0));

    final overdueTasks = allActive.where((t) => t.isOverdue).toList();

    // Agenda window: today + tomorrow (calendar days).
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrowStart = today.add(const Duration(days: 1));
    final dayAfter = today.add(const Duration(days: 2));
    final todayTasks = allActive.where((t) {
      final d = t.dueDate;
      return d != null && d.isBefore(tomorrowStart);
    }).toList();
    final tomorrowTasks = allActive.where((t) {
      final d = t.dueDate;
      return d != null && !d.isBefore(tomorrowStart) && d.isBefore(dayAfter);
    }).toList();

    // Habits (today's routine) + calendar invites for today and tomorrow.
    final habits = ref.watch(habitsProvider).valueOrNull ?? <Habit>[];
    final todayInvites = ref
        .watch(calendarEventsForDayProvider(today))
        .where((e) => e.isInvite)
        .toList();
    final tomorrowInvites = ref
        .watch(calendarEventsForDayProvider(tomorrowStart))
        .where((e) => e.isInvite)
        .toList();

    final counts = (
      today: todayTasks.length,
      active: allActive.length,
      done: doneTasks.length,
      overdue: overdueTasks.length,
    );

    final displayTasks = switch (_filter) {
      FocusFilter.today   => todayTasks,
      FocusFilter.active  => allActive,
      FocusFilter.done    => doneTasks,
      FocusFilter.overdue => overdueTasks,
    };

    // A swipe moves between this screen's own tabs; back past the first leaves.
    return SwipeNav(
      edges: false,
      onSwipe: (dir, _) {
        final i = _filter.index + dir;
        if (i < 0) {
          context.pop();
        } else if (i < FocusFilter.values.length) {
          setState(() => _filter = FocusFilter.values[i]);
        }
      },
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SubHeader(filter: _filter),
        _FilterRow(filter: _filter, counts: counts, onChanged: (f) => setState(() => _filter = f)),
        Expanded(
        child: _filter == FocusFilter.today
            ? _TodayList(
                todayTasks: todayTasks,
                tomorrowTasks: tomorrowTasks,
                habits: habits,
                todayInvites: todayInvites,
                tomorrowInvites: tomorrowInvites,
                colors: colors,
              )
            : _TaskList(tasks: displayTasks, filter: _filter, colors: colors),
      ),
      ],
      ),
    );
  }
}

// ── Sub-header ────────────────────────────────────────────────────────────────

class _SubHeader extends StatelessWidget {
  final FocusFilter filter;
  const _SubHeader({required this.filter});

  String get _title => switch (filter) {
        FocusFilter.today   => "Today's Plan",
        FocusFilter.active  => 'Active Tasks',
        FocusFilter.done    => 'Done',
        FocusFilter.overdue => 'Overdue',
      };

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 6),
      child: Row(
        children: [
          AddBackButton(onTap: () => context.pop()),
          const SizedBox(width: 2),
          Text(
            context.tr(_title),
            style: TextStyle(
              fontFamily: KaalTheme.of(context).type.numberFontFamily,
              fontVariations: [FontVariation('wght', 600)],
              fontSize: 19,
              letterSpacing: -0.5,
              color: colors.ink,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Filter pills ──────────────────────────────────────────────────────────────

class _FilterRow extends StatelessWidget {
  final FocusFilter filter;
  final ({int today, int active, int done, int overdue}) counts;
  final ValueChanged<FocusFilter> onChanged;
  const _FilterRow({required this.filter, required this.counts, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      // Starts at the emoji column of the list below (12 + 54 time + 8 gap).
      padding: const EdgeInsetsDirectional.fromSTEB(74, 0, 12, 8),
      child: Row(
        children: [
          _Pill(label: context.tr('Today'),   count: counts.today,   value: FocusFilter.today,   current: filter, onTap: onChanged),
          const SizedBox(width: 5),
          _Pill(label: context.tr('Active'),  count: counts.active,  value: FocusFilter.active,  current: filter, onTap: onChanged),
          const SizedBox(width: 5),
          _Pill(label: context.tr('Done'),    count: counts.done,    value: FocusFilter.done,    current: filter, onTap: onChanged),
          const SizedBox(width: 5),
          _Pill(label: context.tr('Overdue'), count: counts.overdue, value: FocusFilter.overdue, current: filter, onTap: onChanged),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final int count;
  final FocusFilter value;
  final FocusFilter current;
  final ValueChanged<FocusFilter> onTap;
  const _Pill({
    required this.label,
    required this.count,
    required this.value,
    required this.current,
    required this.onTap,
  });

  bool get _active => value == current;

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    return Semantics(button: true, selected: _active, child: GestureDetector(
      onTap: () => onTap(value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: _active ? const Color(0x1F0A84FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: _active
              ? Border.all(width: 0.5, color: const Color(0x330A84FF))
              : null,
        ),
        child: Text(
          '$label · $count',
          style: TextStyle(
            fontFamily: KaalTheme.of(context).fontFamily,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: _active ? colors.textOrPlain(KaalColors.acc2) : colors.ink3,
            height: 1,
          ),
        ),
      ),
    ));
  }
}

// ── Shared agenda helpers ─────────────────────────────────────────────────────

const int _kUntimed = 100000; // sort key for items with no specific time

/// Format minute-of-day (0–1439) as "6:30 AM"; null/untimed → "—".
String _fmtMinutes(int? min) {
  if (min == null) return '—';
  final h = min ~/ 60;
  final m = min % 60;
  final period = h >= 12 ? 'PM' : 'AM';
  final hr = h % 12 == 0 ? 12 : h % 12;
  return '$hr:${m.toString().padLeft(2, '0')} $period';
}

/// Parse a calendar timeSlot like "9 AM", "2:30 PM" → minute-of-day, or null.
int? _parseSlot(String s) {
  final m = RegExp(r'(\d{1,2})(?::(\d{2}))?\s*(AM|PM)', caseSensitive: false).firstMatch(s);
  if (m == null) return null;
  var h = int.parse(m.group(1)!);
  final min = m.group(2) != null ? int.parse(m.group(2)!) : 0;
  final pm = m.group(3)!.toUpperCase() == 'PM';
  if (h == 12) h = 0;
  if (pm) h += 12;
  return h * 60 + min;
}

// ── Today's plan: one time-ordered list, grouped by calendar day ──────────────

class _TodayList extends ConsumerWidget {
  final List<Task> todayTasks;
  final List<Task> tomorrowTasks;
  final List<Habit> habits;
  final List<CalendarEvent> todayInvites;
  final List<CalendarEvent> tomorrowInvites;
  final KaalColors colors;
  const _TodayList({
    required this.todayTasks,
    required this.tomorrowTasks,
    required this.habits,
    required this.todayInvites,
    required this.tomorrowInvites,
    required this.colors,
  });

  // Merge tasks + habits + invites into one time-sorted timeline.
  List<Widget> _dayRows(BuildContext context, WidgetRef ref, DateTime day,
      List<Task> tasks, List<CalendarEvent> invites) {
    final bars = ref.watch(habitBarsProvider);
    final entries = <_Entry>[
      for (final t in tasks) _taskEntry(context, ref, t),
      for (final h in habits)
        if (habitWeekdays(h.frequencyLabel).contains(day.weekday))
          _Entry(
            order: h.scheduledTime ?? _kUntimed + 5,
            minutes: h.scheduledTime,
            color: Color(h.accentColorValue),
            mark: Text(h.emoji, style: const TextStyle(fontSize: 19)),
            title: h.name,
            subtitle: h.frequencyLabel,
            // The bars are history up to today, so they are left off tomorrow.
            bars: day.day == DateTime.now().day ? bars[h.id] ?? const [] : null,
            trailing: h.streakLabel.isEmpty
                ? null
                : Text(
                    h.streakLabel,
                    style: TextStyle(
                      fontFamily: KaalTheme.of(context).fontFamily,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: colors.textOrPlain(const Color(0xFFFF9500)),
                    ),
                  ),
          ),
      for (final e in invites)
        _Entry(
          order: _parseSlot(e.timeSlot) ?? _kUntimed + 5,
          minutes: _parseSlot(e.timeSlot),
          color: Color(e.colorValue),
          mark: Icon(Icons.event, size: 19, color: Color(e.colorValue)),
          title: e.title,
          subtitle: [context.tr('Invite'), if (e.subtitle.isNotEmpty) e.subtitle].join(' · '),
        ),
    ]..sort((a, b) => a.order != b.order
        ? a.order.compareTo(b.order)
        : a.title.compareTo(b.title));

    if (entries.isEmpty) return const [];
    return [
      _TimelineCap(color: entries.first.color, start: true),
      for (var i = 0; i < entries.length; i++)
        _TimelineRow(
            entry: entries[i],
            next: i + 1 < entries.length ? entries[i + 1].color : entries[i].color),
      _TimelineCap(color: entries.last.color, start: false),
    ];
  }

  _Entry _taskEntry(BuildContext context, WidgetRef ref, Task t) {
    final d = t.dueDate;
    // Left over from an earlier day: first in the plan, its old clock time dropped.
    final now = DateTime.now();
    final carried = d != null && d.isBefore(DateTime(now.year, now.month, now.day));
    final timed = d != null && !carried && !(d.hour == 0 && d.minute == 0);
    final color = switch (t.quadrant) {
      1 => KaalColors.q1,
      2 => KaalColors.q2,
      3 => KaalColors.q3,
      _ => KaalColors.q4,
    };
    final score = t.urgencyScore;
    return _Entry(
      order: carried
          ? -1
          : timed ? d.hour * 60 + d.minute : _kUntimed + t.quadrant.clamp(1, 4),
      minutes: timed ? d.hour * 60 + d.minute : null,
      color: color,
      mark: Icon(Icons.description_outlined, size: 19, color: color),
      title: t.title,
      subtitle: [
        context.tr('TASK'),
        'Q${t.quadrant.clamp(1, 4)}',
        if (t.isOverdue)
          context.tr('Overdue')
        else if (t.dueLabel != null) // some labels carry the score already
          ...t.dueLabel!.split(' · ').where((p) => score == null || !p.startsWith('Score')),
        if (score != null) context.trf('Score {n}', {'n': score.toStringAsFixed(1)}),
      ].join(' · '),
      subtitleColor: t.isOverdue ? colors.textOrPlain(KaalColors.warn) : null,
      onTap: () => context.push('/tasks/taskdetail/${t.id}'),
      trailing: Semantics(
        button: true,
        label: AppL10n.of(context).completeTask,
        child: Semantics(button: true, label: trNow('Done'), child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => ref.read(appDatabaseProvider).tasksDao.toggleDone(t.id, true),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withAlpha(0x1A),
              border: Border.all(width: 0.5, color: color.withAlpha(0x99)),
            ),
            child: Icon(Icons.check_rounded, size: 14, color: color.withAlpha(0x80)),
          ),
        )),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final todayRows = _dayRows(context, ref, now, todayTasks, todayInvites);
    final tomorrowRows = _dayRows(context, ref,
        DateTime(now.year, now.month, now.day + 1), tomorrowTasks, tomorrowInvites);

    if (todayRows.isEmpty && tomorrowRows.isEmpty) {
      return Center(
        child: Text(
          context.tr('Nothing planned'),
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink3),
        ),
      );
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(12, 0, 12, 16 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (todayRows.isNotEmpty) ...[
          _DayHeader(DateFormat.EEEE().format(now)),
          ...todayRows,
        ],
        if (tomorrowRows.isNotEmpty) ...[
          _DayHeader(context.tr('Tomorrow')),
          ...tomorrowRows,
        ],
      ],
    );
  }
}

// Calendar-day separator/header ("TODAY", "TOMORROW").
class _DayHeader extends StatelessWidget {
  final String label;
  const _DayHeader(this.label);

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(54 + 8, 14, 0, 6),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontFamily: KaalTheme.of(context).fontFamily,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
          color: colors.ink2,
          height: 1,
        ),
      ),
    );
  }
}

class _Entry {
  final int order; // place in the day
  final int? minutes;
  final Color color;
  final Widget mark;
  final String title;
  final String subtitle;
  final Color? subtitleColor;
  final List<int>? bars;
  final Widget? trailing;
  final VoidCallback? onTap;
  const _Entry({
    required this.order,
    required this.minutes,
    required this.color,
    required this.mark,
    required this.title,
    required this.subtitle,
    this.subtitleColor,
    this.bars,
    this.trailing,
    this.onTap,
  });
}

/// The small dot that opens and closes a day's line.
class _TimelineCap extends StatelessWidget {
  final Color color;
  final bool start;
  const _TimelineCap({required this.color, required this.start});

  @override
  Widget build(BuildContext context) {
    final dot = Container(
        width: 11, height: 11,
        decoration: BoxDecoration(color: color.withAlpha(0x99), shape: BoxShape.circle));
    final line = Container(width: 5, height: 10, color: color.withAlpha(0x66));
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 54 + 8),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox(
          width: _TimelineRow._dot,
          child: Column(children: start ? [dot, line] : [line, dot]),
        ),
      ),
    );
  }
}

/// Time, a coloured dot joined to the [next] one by a line, then the details
/// in a bordered card.
class _TimelineRow extends StatelessWidget {
  final _Entry entry;
  final Color next;
  const _TimelineRow({required this.entry, required this.next});

  static const _dot = 38.0;

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final font = KaalTheme.of(context).fontFamily;
    return Semantics(button: true, child: GestureDetector(
      onTap: entry.onTap,
      behavior: HitTestBehavior.opaque,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 54,
              height: _dot,
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  height: _dot,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      entry.minutes == null ? '—' : _fmtMinutes(entry.minutes),
                      style: TextStyle(fontFamily: font, fontSize: 11, color: colors.ink3),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: _dot,
              child: Column(
                children: [
                  Container(
                    width: _dot,
                    height: _dot,
                    alignment: Alignment.center,
                    // Soft tint and thin rim, as on the app's other cards.
                    decoration: BoxDecoration(
                      color: entry.color.withAlpha(0x1F),
                      shape: BoxShape.circle,
                      border: Border.all(width: 0.5, color: entry.color.withAlpha(0x99)),
                    ),
                    child: entry.mark,
                  ),
                  Expanded(
                      child: Container(
                        width: 5,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [entry.color.withAlpha(0x66), next.withAlpha(0x66)],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
                constraints: const BoxConstraints(minHeight: _dot),
                decoration: BoxDecoration(
                  borderRadius: KaalShape.card,
                  border: Border.all(width: 0.5, color: entry.color.withAlpha(0x66)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            entry.title,
                            style: TextStyle(
                              fontFamily: font,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: colors.ink,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            entry.subtitle,
                            style: TextStyle(
                              fontFamily: font,
                              fontSize: 11,
                              color: entry.subtitleColor ?? colors.ink3,
                              height: 1.3,
                            ),
                          ),
                          if (entry.bars != null && entry.bars!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            HabitBars(bars: entry.bars!, color: entry.color, height: 4),
                          ],
                        ],
                      ),
                    ),
                    if (entry.trailing != null) ...[
                      const SizedBox(width: 8),
                      entry.trailing!,
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ));
  }
}

// ── List ──────────────────────────────────────────────────────────────────────

class _TaskList extends StatelessWidget {
  final List<Task> tasks;
  final FocusFilter filter;
  final KaalColors colors;
  const _TaskList({required this.tasks, required this.filter, required this.colors});

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return Center(
        child: Text(
          context.tr('No tasks'),
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink3),
        ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(12, 0, 12, 16 + MediaQuery.paddingOf(context).bottom),
      itemCount: tasks.length,
      separatorBuilder: (context, _) => Divider(
        height: 1,
        thickness: 0.5,
        color: colors.bdr,
      ),
      itemBuilder: (context, i) => _TaskRow(task: tasks[i], colors: colors),
    );
  }
}

class _TaskRow extends ConsumerWidget {
  final Task task;
  final KaalColors colors;
  const _TaskRow({required this.task, required this.colors});

  Color get _quadColor => switch (task.quadrant) {
        1 => KaalColors.q1,
        2 => KaalColors.q2,
        3 => KaalColors.q3,
        _ => KaalColors.q4,
      };

  String get _quadLabel => switch (task.quadrant) {
        1 => 'Q1',
        2 => 'Q2',
        3 => 'Q3',
        _ => 'Q4',
      };

  String _subtitle(BuildContext context) {
    final score = task.urgencyScore;
    final parts = <String>[context.tr('TASK'), _quadLabel];
    if (task.isOverdue) parts.add(context.tr('Overdue'));
    if (task.isDone) parts.add(context.tr('Done'));
    if (score != null) parts.add(context.trf('Score {n}', {'n': score.toStringAsFixed(1)}));
    if (task.dueLabel != null && !task.isDone && !task.isOverdue) parts.add(task.dueLabel!);
    return parts.join(' · ');
  }

  String get _timeDisplay {
    final d = task.dueDate;
    if (d == null || (d.hour == 0 && d.minute == 0)) return '—';
    return _fmtMinutes(d.hour * 60 + d.minute);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final qc = _quadColor;
    return Semantics(button: true, child: GestureDetector(
      onTap: () => context.push('/tasks/taskdetail/${task.id}'),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Time
            SizedBox(
              width: 54,
              child: Text(
                _timeDisplay,
                style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily,
                  fontSize: 11,
                  color: colors.ink3,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Type indicator (quadrant dot)
            SizedBox(
              width: 22,
              child: Center(
                child: Container(
                  width: 9, height: 9,
                  decoration: BoxDecoration(color: qc, shape: BoxShape.circle),
                ),
              ),
            ),
            const SizedBox(width: 10),
            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    task.title,
                    style: TextStyle(
                      fontFamily: KaalTheme.of(context).fontFamily,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: task.isDone ? colors.ink3 : colors.ink,
                      decoration: task.isDone ? TextDecoration.lineThrough : null,
                      decorationColor: colors.ink3,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _subtitle(context),
                    style: TextStyle(
                      fontFamily: KaalTheme.of(context).fontFamily,
                      fontSize: 11,
                      color: task.isOverdue ? colors.textOrPlain(KaalColors.warn) : colors.ink3,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Semantics(button: true, child: GestureDetector(
              onTap: () {
                final nowDone = !task.isDone;
                ref.read(appDatabaseProvider).tasksDao.toggleDone(task.id, nowDone);
                if (nowDone) {
                  final navBottom = MediaQuery.viewPaddingOf(context).bottom + 50 + 8;
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(
                      content: Text(
                        '✓  ${task.title}',
                        style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: Colors.white),
                        overflow: TextOverflow.ellipsis,
                      ),
                      backgroundColor: const Color(0xFF1C1C1E),
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      margin: EdgeInsets.fromLTRB(12, 0, 12, navBottom),
                      duration: const Duration(milliseconds: 2000),
                      action: SnackBarAction(
                        label: context.tr('Undo'),
                        // Fixed-dark snackbar — never colors.textOrPlain here.
                        textColor: colors.plainText ? Colors.white : KaalColors.acc2,
                        onPressed: () {
                          ref.read(appDatabaseProvider).tasksDao.toggleDone(task.id, false);
                        },
                      ),
                    ));
                }
              },
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: task.isDone ? qc : qc.withAlpha(0x1A),
                  shape: BoxShape.circle,
                  border: Border.all(width: 0.5, color: qc.withAlpha(0x99)),
                ),
                child: Center(
                  child: Icon(Icons.check_rounded, size: 14,
                      color: task.isDone ? Colors.white : qc.withAlpha(0x80)),
                ),
              ),
            )),
          ],
        ),
      ),
    ));
  }
}
