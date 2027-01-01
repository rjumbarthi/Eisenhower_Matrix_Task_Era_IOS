import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/database.dart' show CalendarEventsCompanion, TasksCompanion;
import '../../data/providers/conflicts_provider.dart';
import '../../data/providers/database_provider.dart';
import '../../l10n/app_l10n.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/add_back_button.dart';
import '../../l10n/now.dart';

class ConflictsScreen extends ConsumerStatefulWidget {
  const ConflictsScreen({super.key});

  @override
  ConsumerState<ConflictsScreen> createState() => _ConflictsScreenState();
}

class _ConflictsScreenState extends ConsumerState<ConflictsScreen> {
  final _dismissed = <String>{};

  static String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dd = DateTime(d.year, d.month, d.day);
    final diff = dd.difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return trNow('Tomorrow');
    if (diff == -1) return trNow('Yesterday');
    final wd = weekdaysShort;
    return diff > 0 && diff < 7 ? wd[d.weekday - 1] : '${wd[d.weekday - 1]} ${d.day}/${d.month}';
  }

  Future<void> _move(ScheduledItem item, DateTime to) async {
    final db = ref.read(appDatabaseProvider);
    if (item.taskId case final id?) {
      await db.tasksDao.updateTask(id, TasksCompanion(dueDate: Value(to)));
    } else if (item.eventId case final id?) {
      await db.calendarDao.updateEvent(id, CalendarEventsCompanion(
        eventDate: Value(DateTime(to.year, to.month, to.day)),
        timeSlot: Value(fmtTime(to)),
      ));
    }
    // Streams rebuild → conflicts recompute automatically.
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;

    final all = ref.watch(conflictsProvider);
    final conflicts = all.where((c) => !_dismissed.contains(c.key)).toList();
    final items = ref.watch(scheduledItemsProvider);
    final scheduledCount = items.length;
    final now = DateTime.now();
    final l = AppL10n.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Sub-bar
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 6),
          child: Row(
            children: [
              AddBackButton(onTap: () => context.pop()),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l.conflicts,
                        style: TextStyle(
                            fontFamily: KaalTheme.of(context).fontFamily,
                            fontVariations: const [FontVariation('wght', 600)],
                            fontSize: 19,
                            letterSpacing: -0.5,
                            color: colors.ink,
                            height: 1.1)),
                    Text(
                      conflicts.isEmpty
                          ? trNow("No scheduling conflicts")
                          : trNowN(conflicts.length, "{n} scheduling conflict detected", "{n} scheduling conflicts detected"),
                      style: TextStyle(
                          fontFamily: KaalTheme.of(context).fontFamily,
                          fontSize: 11,
                          color: colors.ink3,
                          height: 1.2),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            children: [
              if (conflicts.isEmpty)
                _AllClearCard(colors: colors, scheduledCount: scheduledCount)
              else ...[
                for (final c in conflicts) ...[
                  _ConflictCard(
                    colors: colors,
                    conflict: c,
                    move: suggestMove(c, items, now),
                    onMove: _move,
                    onDismiss: () => setState(() => _dismissed.add(c.key)),
                  ),
                  const SizedBox(height: 8),
                ],
                _AllClearCard(
                  colors: colors,
                  scheduledCount: scheduledCount,
                  footer: true,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ── Conflict card ─────────────────────────────────────────────────────────────

class _ConflictCard extends StatelessWidget {
  final KaalColors colors;
  final TaskConflict conflict;
  final ({ScheduledItem item, DateTime start})? move;
  final void Function(ScheduledItem item, DateTime newStart) onMove;
  final VoidCallback onDismiss;

  const _ConflictCard({
    required this.colors,
    required this.conflict,
    required this.move,
    required this.onMove,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final overlap = conflict.overlap;
    final accent = overlap ? const Color(0xFFFF6B6B) : const Color(0xFFFFB900);
    final bg = overlap ? const Color(0x12FF453A) : const Color(0x12FFB900);
    final bdr = overlap ? const Color(0x4DFF453A) : const Color(0x4DFFB900);
    final a = conflict.a;
    final b = conflict.b;

    final m = move;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(width: 0.5, color: bdr),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 14, color: accent),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '${overlap ? 'Overlap' : 'Back-to-back'} — '
                  '${_ConflictsScreenState._dayLabel(a.start)} ${fmtTime(b.start)}',
                  style: TextStyle(
                      fontFamily: KaalTheme.of(context).fontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: KaalTheme.of(context).colors.textOrPlain(accent)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          _ItemRow(colors: colors, sched: a),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Text(
              overlap
                  ? '⚡ ${trfNow('Overlaps by {n} min', {'n': conflict.minutes})}'
                  : conflict.minutes == 0
                      ? trNow("No buffer between them")
                      : trfNow('Only {n} min between them', {'n': conflict.minutes}),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: KaalTheme.of(context).colors.textOrPlain(accent)),
            ),
          ),
          _ItemRow(colors: colors, sched: b),
          const SizedBox(height: 9),
          if (m != null) ...[
            Text(
              trfNow("Next empty spot for \"{title}\"", {'title': m.item.title}),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3),
            ),
            const SizedBox(height: 5),
          ],
          Row(
            children: [
              if (m != null) ...[
                Expanded(
                  flex: 2,
                  child: _ActionBtn(
                    label: trfNow("Move to {start} {startx}", {'start': _ConflictsScreenState._dayLabel(m.start), 'startx': fmtTime(m.start)}),
                    filled: true,
                    accent: overlap ? KaalColors.acc : accent,
                    onTap: () => onMove(m.item, m.start),
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: _ActionBtn(
                  label: m == null ? trNow("Dismiss") : trNow("Ignore"),
                  filled: false,
                  accent: accent,
                  onTap: onDismiss,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  final KaalColors colors;
  final ScheduledItem sched;
  const _ItemRow({required this.colors, required this.sched});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(width: 3, color: sched.color)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(sched.title,
              style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: colors.ink)),
          Text(sched.meta,
              style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3)),
        ],
      ),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final String label;
  final bool filled;
  final Color accent;
  final VoidCallback onTap;
  const _ActionBtn({
    required this.label,
    required this.filled,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(button: true, child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: filled ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: filled
              ? null
              : Border.all(width: 0.5, color: accent.withAlpha(0x66)),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontFamily: KaalTheme.of(context).fontFamily,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: filled ? Colors.white : KaalTheme.of(context).colors.textOrPlain(accent),
          ),
        ),
      ),
    ));
  }
}

// ── All-clear / empty state ───────────────────────────────────────────────────

class _AllClearCard extends StatelessWidget {
  final KaalColors colors;
  final int scheduledCount;
  final bool footer;
  const _AllClearCard({
    required this.colors,
    required this.scheduledCount,
    this.footer = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(12, footer ? 10 : 18, 12, footer ? 10 : 18),
      decoration: BoxDecoration(
        color: const Color(0x0F7FBA00),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(width: 0.5, color: const Color(0x337FBA00)),
      ),
      child: Column(
        children: [
          Text(
            footer ? trNow("Rest of your schedule looks clear") : trNow("✓ No conflicts"),
            style: TextStyle(
                fontFamily: KaalTheme.of(context).fontFamily,
                fontSize: footer ? 12 : 14,
                fontWeight: FontWeight.w700,
                color: KaalTheme.of(context).colors.textOrPlain(colors.successFg)),
          ),
          const SizedBox(height: 3),
          Text(
            scheduledCount == 0
                ? trNow("Schedule tasks with a time and duration to spot clashes here.")
                : footer
                    ? trNowN(scheduledCount, "Your other {n} scheduled item doesn't clash.", "Your other {n} scheduled items don't clash.")
                    : trNowN(scheduledCount, "Your {n} scheduled item doesn't clash.", "Your {n} scheduled items don't clash."),
            textAlign: TextAlign.center,
            style: TextStyle(
                fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3, height: 1.4),
          ),
        ],
      ),
    );
  }
}
