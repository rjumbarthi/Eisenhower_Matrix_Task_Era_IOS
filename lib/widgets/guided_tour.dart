import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_l10n.dart';
import '../routing/routes.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';

/// First-run guided tour: one card per "how do I add X", each with a
/// "Show me" button that opens the real screen. Shown once automatically
/// (see [maybeShowGuidedTour]) and replayable from Settings.
const _kTourSeen = 'kaal.tourSeen';

class _Step {
  final IconData icon;
  final String title, body;
  final String? route;
  const _Step(this.icon, this.title, this.body, [this.route]);
}

const _steps = [
  _Step(Icons.waving_hand_rounded, 'Welcome to TaskEra',
      'A quick tour of how to add things. Tap Show me on any step to try it now.'),
  _Step(Icons.check_box_outlined, 'Add a task',
      'On the Tasks tab, tap + and choose Task. Type a title, pick a quadrant, then tap Save.',
      KaalRoutes.tasksQuickAdd),
  _Step(Icons.flag_outlined, 'Set a goal',
      'On the Focus tab, open Goals and tap +. Name your goal and tap Save.',
      '/focus/editgoal'),
  _Step(Icons.favorite_border_rounded, 'Build a habit',
      'Open the Habits tab (the heart) and tap +. Choose how often, then check it off each day.',
      KaalRoutes.habitsAddHabit),
  _Step(Icons.calendar_month_outlined, 'Calendar and invites',
      'Open the Calendar tab and tap + to block time. Connect Google or Outlook to see your invites and reply to them.',
      KaalRoutes.calSync),
  _Step(Icons.sticky_note_2_outlined, 'Write a note',
      'Open the Notes tab and tap + to start writing.',
      KaalRoutes.notesEditor),
];

/// Shows the tour once per install. Returns true if it was shown.
bool maybeShowGuidedTour(BuildContext context, SharedPreferences prefs) {
  if (prefs.getBool(_kTourSeen) ?? false) return false;
  prefs.setBool(_kTourSeen, true);
  showGuidedTour(context);
  return true;
}

Future<void> showGuidedTour(BuildContext context, {int start = 0}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x8C000000),
      builder: (_) => _TourSheet(hostContext: context, start: start),
    );

class _TourSheet extends StatefulWidget {
  final BuildContext hostContext; // for navigating after the sheet closes
  final int start;
  const _TourSheet({required this.hostContext, required this.start});
  @override
  State<_TourSheet> createState() => _TourSheetState();
}

class _TourSheetState extends State<_TourSheet> {
  late int _i = widget.start;

  @override
  Widget build(BuildContext context) {
    final font = KaalTheme.of(context).fontFamily;
    final step = _steps[_i];
    final last = _i == _steps.length - 1;
    void close() => Navigator.of(context).pop();

    // Fixed-dark surface (like the + chooser sheet), so text stays white.
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        decoration: BoxDecoration(
          color: const Color(0xFF1C1C24),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(width: 0.5, color: const Color(0x1AFFFFFF)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Text(context.trf('Step {n} of {total}', {'n': _i + 1, 'total': _steps.length}),
                  style: TextStyle(fontFamily: font, fontSize: 11, color: const Color(0x99FFFFFF))),
              const Spacer(),
              if (!last)
                GestureDetector(
                  onTap: close,
                  child: Text(context.tr('Skip tour'),
                      style: TextStyle(fontFamily: font, fontSize: 12, color: const Color(0xB3FFFFFF))),
                ),
            ]),
            const SizedBox(height: 14),
            Icon(step.icon, size: 30, color: KaalColors.acc2),
            const SizedBox(height: 10),
            Text(context.tr(step.title),
                style: TextStyle(fontFamily: font, fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 6),
            Text(context.tr(step.body),
                style: TextStyle(fontFamily: font, fontSize: 13.5, height: 1.45, color: const Color(0xD9FFFFFF))),
            const SizedBox(height: 16),
            Row(children: [
              for (var d = 0; d < _steps.length; d++)
                Container(
                  width: d == _i ? 16 : 6, height: 6,
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(
                    color: d == _i ? KaalColors.acc : const Color(0x40FFFFFF),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              const Spacer(),
              if (step.route != null)
                _Btn(context.tr('Show me'), filled: false, onTap: () async {
                  // Resume the tour on the next step once the user comes back,
                  // so "Show me" doesn't silently end it.
                  final host = widget.hostContext, next = _i + 1;
                  close();
                  await host.push(step.route!);
                  if (host.mounted && next < _steps.length) showGuidedTour(host, start: next);
                }),
              const SizedBox(width: 8),
              _Btn(last ? context.tr('Get started') : context.tr('Next'), filled: true,
                  onTap: last ? close : () => setState(() => _i++)),
            ]),
          ],
        ),
      ),
    );
  }
}

class _Btn extends StatelessWidget {
  final String label;
  final bool filled;
  final VoidCallback onTap;
  const _Btn(this.label, {required this.filled, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: filled ? KaalColors.acc : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(width: 0.8, color: filled ? KaalColors.acc : const Color(0x4DFFFFFF)),
          ),
          child: Text(label,
              style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily,
                  fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
        ),
      );
}
