import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_l10n.dart';
import '../l10n/onboarding_strings.dart';
import '../routing/routes.dart';
import '../services/analytics_service.dart';
import '../settings/kaal_settings.dart';
import '../settings/prefs_provider.dart';
import 'appearance_controls.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';
import '../l10n/now.dart';

/// First-run guided tour: walks the real screens one step at a time. Each step
/// moves the app to its screen while a dimmed layer blocks taps, so nothing is
/// added or changed until the tour ends. Shown once automatically on the Tasks
/// tab (see [maybeShowGuidedTour]) and replayable from Settings.
const _kTourSeen = 'kaal.tourSeen';
const kFocusVisitedKey = 'kaal.focusVisited';
const _kFirstRunAt = 'kaal.firstRunAt';

class _Step {
  final IconData icon;
  final String title, body, route;
  const _Step(this.icon, this.title, this.body, this.route);
}

// The tour ends on Goals, then returns to Tasks.
const _steps = [
  _Step(Icons.grid_view_rounded, 'Tasks',
      'Your tasks, sorted into four quadrants. Tap + here to add one after the tour.',
      KaalRoutes.tasks),
  _Step(Icons.favorite_border_rounded, 'Habits',
      'Daily and weekly habits with streaks. Check one off each day.',
      KaalRoutes.habits),
  _Step(Icons.calendar_month_outlined, 'Calendar',
      'Tasks and meetings on one timeline. Connect Google or Outlook from here.',
      KaalRoutes.cal),
  _Step(Icons.sticky_note_2_outlined, 'Notes',
      'Ideas, lists and imported notes. Turn any note into a task.',
      KaalRoutes.notes),
  _Step(Icons.bolt_rounded, 'Focus dashboard',
      'Swipe left or right to switch between Focus and Tasks.',
      KaalRoutes.focus),
  // Opens on Focus, taps the goals card there, then follows it (see _demo).
  _Step(Icons.flag_outlined, 'Goals',
      'Bigger goals with milestones. Link tasks to see your progress.',
      KaalRoutes.focus),
  // The questions and looks; its body is _YourStyle, not this text.
  _Step(Icons.tune_rounded, 'Let TaskEra know who you are', '', KaalRoutes.tasks),
];

const _focusStep = 4, _goalsStep = 5, _styleStep = 6;

/// On the Focus screen's goals card, so the tour can point at it.
final focusGoalsKey = GlobalKey();

/// Shows the tour once per install. Returns true if it was shown.
bool maybeShowGuidedTour(BuildContext context, SharedPreferences prefs) {
  if (prefs.getBool(_kTourSeen) ?? false) return false;
  prefs.setBool(_kTourSeen, true);
  prefs.setInt(_kFirstRunAt, DateTime.now().millisecondsSinceEpoch);
  showGuidedTour(context);
  return true;
}

OverlayEntry? _entry;

/// True while any tour step is on screen.
bool get tourRunning => _entry != null;

bool tourSeen(SharedPreferences prefs) => prefs.getBool(_kTourSeen) ?? false;

/// True while the first-run tour runs, so the router lets it visit the tabs
/// before onboarding and sign-in.
bool firstRunTourActive = false;

/// The tour as part of first run: ends on [next] instead of the Tasks tab.
void showFirstRunTour(BuildContext context, SharedPreferences prefs,
    {required String next}) {
  prefs.setBool(_kTourSeen, true);
  prefs.setInt(_kFirstRunAt, DateTime.now().millisecondsSinceEpoch);
  firstRunTourActive = true;
  showGuidedTour(context, next: next);
}

/// Starts the tour (no-op while one is already running).
void showGuidedTour(BuildContext context, {String next = KaalRoutes.tasks}) {
  if (_entry != null) return;
  final router = GoRouter.of(context);
  // Root overlay, not a route: it stays on top while the steps switch tabs.
  final overlay = Overlay.of(context, rootOverlay: true);
  var current = 0;
  // Every step shown is recorded, so a tour abandoned by closing the app still
  // shows how far it got.
  void reached(int i) {
    current = i;
    AnalyticsService.instance.capture('tour_step',
        props: {'step': i + 1, 'name': _steps[i].title, 'total': _steps.length});
  }

  void end() {
    // "Skip tour" only exists before the last step.
    AnalyticsService.instance.capture('tour_ended',
        props: {'step': current + 1, 'skipped': current < _steps.length - 1});
    _entry?.remove();
    _entry = null;
    firstRunTourActive = false;
    router.go(next);
  }
  _entry = OverlayEntry(
    builder: (_) => _Tour(
      onStep: (i) {
        reached(i);
        router.go(_steps[i].route);
      },
      onPeek: router.go,
      onEnd: end,
    ),
  );
  overlay.insert(_entry!);
  reached(0);
  router.go(_steps.first.route);
}

/// Replays only the Focus dashboard step during tab changes in the first two days.
void maybeShowFocusDiscoveryStep(
    BuildContext context, SharedPreferences prefs) {
  if (_entry != null || (prefs.getBool(kFocusVisitedKey) ?? false)) return;
  final now = DateTime.now();
  final startedAt = prefs.getInt(_kFirstRunAt) ?? now.millisecondsSinceEpoch;
  if (!prefs.containsKey(_kFirstRunAt)) prefs.setInt(_kFirstRunAt, startedAt);
  final elapsed = now.millisecondsSinceEpoch - startedAt;
  if (elapsed < 0 || elapsed > const Duration(days: 2).inMilliseconds) return;

  final overlay = Overlay.of(context, rootOverlay: true);
  void dismiss() {
    _entry?.remove();
    _entry = null;
  }
  _entry = OverlayEntry(
    builder: (_) => _Tour(
      initialStep: _focusStep,
      singleStep: true,
      onStep: (_) {},
      onEnd: dismiss,
    ),
  );
  overlay.insert(_entry!);
}

class _Tour extends StatefulWidget {
  final ValueChanged<int> onStep;
  /// Moves the app within a step, to show how a screen is reached.
  final ValueChanged<String>? onPeek;
  final VoidCallback onEnd;
  final int initialStep;
  final bool singleStep;
  const _Tour({
    required this.onStep,
    this.onPeek,
    required this.onEnd,
    this.initialStep = 0,
    this.singleStep = false,
  });
  @override
  State<_Tour> createState() => _TourState();
}

class _TourState extends State<_Tour> with SingleTickerProviderStateMixin {
  // Drives the flashing arrow on the Focus step (points at the Focus icon).
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 650), value: 1);
  int _i = 0;
  bool _swipeRight = true;
  Timer? _demoTimer;
  Offset? _tapAt; // where the Goals step shows a tap

  bool get _isSwipeStep => _i == _focusStep;

  @override
  void initState() {
    super.initState();
    _i = widget.initialStep;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.value = 1;
    } else {
      _pulse.repeat(reverse: true);
    }
    _demo();
  }

  /// Focus step: the screens really slide between Focus and Tasks. Goals step:
  /// a tap on the Focus screen's goals card, then the Goals screen.
  void _demo() {
    _demoTimer?.cancel();
    _tapAt = null;
    final still = MediaQuery.disableAnimationsOf(context);
    final peek = widget.onPeek;
    if (peek == null) return;
    if (_i == _goalsStep) {
      if (still) {
        _demoTimer = Timer(Duration.zero, () => peek(KaalRoutes.goals));
        return;
      }
      _demoTimer = Timer(const Duration(milliseconds: 500), () async {
        final card = focusGoalsKey.currentContext;
        if (card != null) {
          await Scrollable.ensureVisible(card,
              alignment: 0.1, duration: const Duration(milliseconds: 250));
        }
        if (!mounted || _i != _goalsStep) return;
        final box = card != null && card.mounted ? card.findRenderObject() as RenderBox? : null;
        if (box != null && box.hasSize) {
          setState(() => _tapAt = box.localToGlobal(Offset(box.size.width / 2, 16)));
        }
        _demoTimer = Timer(const Duration(milliseconds: 1400), () {
          setState(() => _tapAt = null);
          peek(KaalRoutes.goals);
        });
      });
    } else if (_isSwipeStep && !still) {
      var onTasks = false;
      _demoTimer = Timer.periodic(const Duration(milliseconds: 1600), (_) {
        onTasks = !onTasks;
        setState(() => _swipeRight = !onTasks);
        peek(onTasks ? KaalRoutes.tasks : KaalRoutes.focus);
      });
    }
  }

  void _go(int i) {
    setState(() => _i = i);
    widget.onStep(i);
    _demo();
  }

  void _onSwipe(DragEndDetails d) {
    var v = d.primaryVelocity ?? 0;
    if (Directionality.of(context) == TextDirection.rtl) v = -v;
    if (v < 0 && _i < _steps.length - 1) _go(_i + 1);
    if (v > 0 && _i > 0) _go(_i - 1);
  }

  @override
  void dispose() {
    _demoTimer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final font = KaalTheme.of(context).fontFamily;
    final step = _steps[_i];
    final last = widget.singleStep || _i == _steps.length - 1;

    return Material(
      type: MaterialType.transparency,
      // Swiping moves through the tour; the app underneath never sees it.
      child: GestureDetector(
        onHorizontalDragEnd: widget.singleStep ? null : _onSwipe,
        child: Stack(children: [
        // Light enough to see the screen behind; absorbs every tap on it.
        const Positioned.fill(child: AbsorbPointer(child: ColoredBox(color: Color(0x66000000)))),
        if (_tapAt != null)
          Positioned(
            left: _tapAt!.dx - 20,
            top: _tapAt!.dy - 6,
            child: IgnorePointer(
              child: ScaleTransition(
                scale: Tween(begin: 0.8, end: 1.15).animate(_pulse),
                child: const Icon(Icons.touch_app_rounded, size: 40, color: KaalColors.acc2),
              ),
            ),
          ),
        if (_i == _focusStep)
          // Centred under the Focus icon: the top bar starts 4px in, the icon box is
          // 42 wide and its row 40 tall.
          PositionedDirectional(
            start: 4 + 21 - 17,
            top: math.max(12.0, MediaQuery.paddingOf(context).top) + 40,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _pulse,
                // Blinks and nudges up toward the icon.
                builder: (_, child) => Opacity(
                  opacity: 0.25 + 0.75 * _pulse.value,
                  child: Transform.translate(offset: Offset(0, -6 * _pulse.value), child: child),
                ),
                child: const Icon(Icons.north_rounded, size: 34, color: KaalColors.acc2),
              ),
            ),
          ),
        Positioned(
          // The last card is tall, so it sits lower.
          left: 0, right: 0, bottom: _i == _styleStep ? 0 : 64,
          child: SafeArea(
            top: false,
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
              // Fixed-dark surface (like the + chooser sheet), so text stays white.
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
                      Semantics(button: true, child: GestureDetector(
                        onTap: widget.onEnd,
                        child: Text(context.tr('Skip tour'),
                            style: TextStyle(fontFamily: font, fontSize: 13, color: const Color(0xB3FFFFFF))),
                      )),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Icon(step.icon, size: 24, color: KaalColors.acc2),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(context.tr(step.title),
                          style: TextStyle(fontFamily: font, fontSize: 19, fontWeight: FontWeight.w700, color: Colors.white)),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  if (_i == _styleStep)
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.5),
                      child: const SingleChildScrollView(child: _YourStyle()),
                    )
                  else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(context.tr(step.body),
                            style: TextStyle(fontFamily: font, fontSize: 13, height: 1.45, color: const Color(0xD9FFFFFF))),
                      ),
                      if (_isSwipeStep) ...[
                        const SizedBox(width: 8),
                        AnimatedSlide(
                          offset: _swipeRight ? const Offset(0.18, 0) : const Offset(-0.18, 0),
                          duration: const Duration(milliseconds: 450),
                          curve: Curves.easeInOut,
                          child: const Icon(Icons.swipe_rounded, size: 24, color: KaalColors.acc2),
                        ),
                      ],
                    ],
                  ),
                  // First run: using the app accepts the terms, so say so here.
                  if (firstRunTourActive) ...[
                    const SizedBox(height: 10),
                    Text(
                      [AppL10n.of(context).consentPre, AppL10n.of(context).termsShort,
                       AppL10n.of(context).andWord, AppL10n.of(context).privacyPolicy,
                       AppL10n.of(context).consentPost].join(),
                      style: TextStyle(fontFamily: font, fontSize: 11, height: 1.4, color: const Color(0x99FFFFFF)),
                    ),
                  ],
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
                    if (_i > 0 && !widget.singleStep) ...[
                      _Btn(context.tr('Back'), filled: false, onTap: () => _go(_i - 1)),
                      const SizedBox(width: 8),
                    ],
                    _Btn(last ? context.tr('Get started') : context.tr('Next'), filled: true,
                        onTap: last ? widget.onEnd : () => _go(_i + 1)),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ]),
      ),
    );
  }
}

/// Who you are, focus style, peak hours, theme, font and hand. Each tap is
/// saved at once; the Profile "Your style" card reads the first three.
class _YourStyle extends ConsumerStatefulWidget {
  const _YourStyle();
  @override
  ConsumerState<_YourStyle> createState() => _YourStyleState();
}

class _YourStyleState extends ConsumerState<_YourStyle> {
  static const _fonts = ['System', 'Serif', 'Rounded', 'Mono', 'Caveat Brush', 'Finger Paint'];

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final font = KaalTheme.of(context).fontFamily;
    final prefs = ref.watch(sharedPreferencesProvider);
    final s = ref.watch(kaalSettingsProvider);
    final n = ref.read(kaalSettingsProvider.notifier);

    Widget chips(String title, List<String> labels, int? selected, ValueChanged<int> onTap) =>
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: TextStyle(fontFamily: font, fontSize: 11, color: const Color(0x99FFFFFF))),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (var i = 0; i < labels.length; i++)
                Semantics(button: true, selected: selected == i, child: GestureDetector(
                  onTap: () => onTap(i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: selected == i ? KaalColors.acc : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(width: 0.8,
                          color: selected == i ? KaalColors.acc : const Color(0x4DFFFFFF)),
                    ),
                    child: Text(labels[i],
                        style: TextStyle(fontFamily: font, fontSize: 13, color: Colors.white)),
                  ),
                )),
            ]),
          ]),
        );

    Widget answer(String title, List<String> labels, String key) =>
        chips(title, labels, prefs.getInt(key), (i) async {
          await prefs.setInt(key, i);
          if (mounted) setState(() {});
        });

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      answer(l.whoSub, [for (final o in l.roleOpts) o.$1], 'kaal.onboard.role'),
      answer(l.focusStyleTitle, [for (final o in l.focusOpts) o.$1], 'kaal.onboard.focusStyle'),
      answer(l.peakHoursTitle, l.peakOpts, 'kaal.onboard.peakHours'),
      chips(l.themeAndAppearance, [for (final o in kThemeOptions) context.tr(o)], s.theme, n.setTheme),
      chips(l.fontStyle, [for (final o in _fonts) context.tr(o)], s.font, n.setFont),
      chips(context.tr('Which hand do you use?'),
          [context.tr('Right-handed'), context.tr('Left-handed')],
          s.sw('leftHanded') ? 1 : 0, (i) => n.toggle('leftHanded', i == 1)),
    ]);
  }
}

class _Btn extends StatelessWidget {
  final String label;
  final bool filled;
  final VoidCallback onTap;
  const _Btn(this.label, {required this.filled, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(button: true, child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: filled ? KaalColors.acc : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(width: 0.8, color: filled ? KaalColors.acc : const Color(0x4DFFFFFF)),
          ),
          child: Text(trNow(label),
              style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily,
                  fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
        ),
      ));
}
