import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/providers/calendar_provider.dart';
import '../l10n/app_l10n.dart';
import '../routing/routes.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';

const _monthNames = ['', 'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'];

/// Calendar tab header. Row 1: title · ‹ month › · actions.
/// Row 2: events count (expands events into the grid) · year · connections + view.
/// The outer columns are equal, so the year sits exactly under the month.
class CalendarTopBar extends ConsumerWidget {
  final String title;
  final List<Widget> actions;
  final Widget? leading;
  const CalendarTopBar({super.key, required this.title, required this.actions, this.leading});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = KaalTheme.of(context);
    final colors = t.colors;
    final view = ref.watch(calendarViewProvider);
    final count = ref.watch(calendarViewEventsProvider).length;
    void set(CalendarView v) => ref.read(calendarViewProvider.notifier).state = v;

    TextStyle style(double size, FontWeight weight, Color color) => TextStyle(
        fontFamily: t.fontFamily, fontSize: size, fontWeight: weight, color: color, height: 1);

    Widget arrow(IconData icon, String label, int step) => Semantics(
          button: true,
          label: label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => set(view.step(step)),
            child: SizedBox(width: 28, height: 38, child: Icon(icon, size: 20, color: colors.ink2)),
          ),
        );

    // Tapping the month or year returns to today.
    Widget toToday(Widget child) => Semantics(
          button: true,
          hint: AppL10n.of(context).today,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => set(view.copyWith(day: DateTime.now())),
            child: child,
          ),
        );

    Widget viewBtn(String label, bool month) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => set(view.copyWith(month: month)),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: view.month == month ? KaalColors.acc : Colors.transparent,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(label,
                style: style(10, FontWeight.w600, view.month == month ? Colors.white : colors.ink3)),
          ),
        );

    return Padding(
      padding: EdgeInsets.fromLTRB(12, max(12.0, MediaQuery.of(context).padding.top), 4, 4),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          if (leading != null) leading!,
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(title, style: t.type.topBarTitle.copyWith(color: colors.ink)),
              ),
            ),
          ),
          arrow(Icons.chevron_left_rounded, view.month ? 'Previous month' : 'Previous week', -1),
          toToday(SizedBox(
            width: 68,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(_monthNames[view.day.month], style: style(14, FontWeight.w700, colors.ink)),
            ),
          )),
          arrow(Icons.chevron_right_rounded, view.month ? 'Next month' : 'Next week', 1),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(children: actions),
            ),
          ),
        ]),
        Row(children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                button: true,
                expanded: view.expanded,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => set(view.copyWith(expanded: !view.expanded)),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 5, 4, 5),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('$count ${count == 1 ? 'event' : 'events'}',
                            style: style(11, FontWeight.w600, colors.ink2)),
                        Icon(
                            view.expanded
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: colors.ink2),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
          toToday(Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
            child: Text('${view.day.year}', style: style(12, FontWeight.w600, colors.ink2)),
          )),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => context.push(KaalRoutes.calSync),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(width: 0.5, color: colors.bdr),
                      ),
                      child: Text(AppL10n.of(context).connections,
                          style: style(10, FontWeight.w600, colors.ink3)),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.all(1),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(width: 0.5, color: colors.bdr),
                    ),
                    child: Row(children: [viewBtn('Month', true), viewBtn('Week', false)]),
                  ),
                ]),
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}
