import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers/calendar_provider.dart';
import '../l10n/app_l10n.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';
import 'kaal_top_bar.dart';
import '../l10n/now.dart';

List<String> get _monthNames => ['', ...monthsLong];

/// Calendar's shared title bar with its date and view controls below the title.
class CalendarTopBar extends ConsumerWidget {
  final String title;
  final List<Widget> actions;
  final Widget? leading;
  final Widget? syncStatus;

  const CalendarTopBar({
    super.key,
    required this.title,
    required this.actions,
    this.leading,
    this.syncStatus,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(calendarViewProvider);
    final count = ref.watch(calendarViewEventsProvider).length;
    final t = KaalTheme.of(context);
    return LayoutBuilder(builder: (context, box) {
      // Where the "Su" weekday label starts in the grid below: 12px grid padding, 7 equal
      // cells, label centered in its cell (mirrors calendar_screen.dart _WeekdayRow).
      final su = TextPainter(
        text: TextSpan(text: calendarWeekdayHeader.first, style: TextStyle(fontFamily: t.fontFamily, fontSize: 9, height: 1)),
        textDirection: TextDirection.ltr,
      )..layout();
      final cell = (box.maxWidth - 24) / 7;
      final suX = 12 + (cell - su.width) / 2;
      return KaalTopBar(
        title: title,
        subtitle: '$count ${count == 1 ? 'event' : 'events'}',
        subtitleOnTap: () => ref.read(calendarViewProvider.notifier).state =
            view.copyWith(expanded: !view.expanded),
        actions: actions,
        leading: leading,
        bottomPadding: 0.5,
        contentInset: suX,
        // The air after the Month/Week toggle is on this row only, so the icons
        // above sit where they do on every other screen.
        bottomRow: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: _CalendarControls(syncStatus: syncStatus),
        ),
      );
    });
  }
}

// Tap-box width of each chevron; the left one is shifted out so the month name aligns.
const double _arrowW = 24;

class _CalendarControls extends ConsumerWidget {
  final Widget? syncStatus;
  const _CalendarControls({this.syncStatus});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = KaalTheme.of(context);
    final colors = t.colors;
    final view = ref.watch(calendarViewProvider);
    void set(CalendarView v) => ref.read(calendarViewProvider.notifier).state = v;

    TextStyle style(double size, FontWeight weight, Color color) => TextStyle(
          fontFamily: t.fontFamily,
          fontSize: size,
          fontWeight: weight,
          color: color,
          height: 1,
        );

    Widget arrow(IconData icon, String label, int step) => Semantics(
          button: true,
          label: label,
          child: Semantics(button: true, label: trNow('Next'), child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => set(view.step(step)),
            child: SizedBox(
              width: _arrowW,
              height: 32,
              child: Icon(icon, size: 20, color: colors.ink2),
            ),
          )),
        );

    Widget toToday(Widget child) => Semantics(
          button: true,
          hint: AppL10n.of(context).today,
          child: Semantics(button: true, label: trNow('Today'), child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => set(view.copyWith(day: DateTime.now())),
            child: child,
          )),
        );

    Widget viewBtn(String label, bool month) => Semantics(button: true, child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => set(view.copyWith(month: month)),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: view.month == month ? KaalColors.acc : Colors.transparent,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(label,
                style: style(10, FontWeight.w600,
                    view.month == month ? Colors.white : colors.ink3)),
          ),
        ));

    return Row(
      children: [
        // Expanded keeps the Month/Week toggle pinned to the right edge. Layout is
        // ‹ Month › Year; the group is shifted left by one arrow so the month name's first
        // letter (not the arrow) lines up with the subtitle and the "Su" label.
        Expanded(
          child: Transform.translate(
            offset: const Offset(-_arrowW, 0),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                arrow(Icons.chevron_left_rounded,
                    view.month ? trNow("Previous month") : trNow("Previous week"), -1),
                toToday(Text(_monthNames[view.day.month],
                    style: style(14, FontWeight.w700, colors.ink))),
                arrow(Icons.chevron_right_rounded,
                    view.month ? trNow("Next month") : trNow("Next week"), 1),
                toToday(Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                  child: Text('${view.day.year}',
                      style: style(12, FontWeight.w600, colors.ink2)),
                )),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (syncStatus != null) syncStatus!,
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.all(1),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(width: 0.5, color: colors.bdr),
              ),
              child: Row(children: [
                viewBtn(trNow("Month"), true),
                viewBtn('Week', false),
              ]),
            ),
          ]),
        ),
      ],
    );
  }
}
