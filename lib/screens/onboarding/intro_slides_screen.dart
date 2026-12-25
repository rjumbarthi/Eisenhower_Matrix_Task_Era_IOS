import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_l10n.dart';
import '../../routing/routes.dart';
import '../../services/analytics_service.dart';
import '../../settings/app_launch_prefs.dart';
import '../../settings/prefs_provider.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/wallpaper_background.dart';
import 'slide_previews.dart';

/// First-install feature slides, shown once before onboarding.
/// Flow: Slides → Look (theme + font) → Onboarding → Sign up → Pro prompt → Tasks tab → guided tour.
class _Slide {
  final IconData icon;
  final Color color;
  final String title, body;
  final List<String> points;
  const _Slide(this.icon, this.color, this.title, this.body, this.points);
}

const _slides = [
  _Slide(Icons.grid_view_rounded, Color(0xFF7C83F7), 'Tasks',
      'Sort every task by what matters: Do, Schedule, Delegate, Eliminate.',
      ['Four quadrants on the Tasks tab', 'Due dates, labels and checklists', 'Swipe to finish or move a task']),
  _Slide(Icons.bolt_rounded, Color(0xFFF2A45E), 'Do This Task Now',
      'One card that always shows the single next thing to do.',
      ['Picked from your most urgent work', 'Start a focus timer in one tap', 'Also on your lock screen and widgets']),
  _Slide(Icons.favorite_rounded, Color(0xFFE87998), 'Habits',
      'Build routines that stick, one check-in a day.',
      ['Daily or weekly habits', 'Streaks that keep you going', 'Reminders at the time you choose']),
  _Slide(Icons.card_giftcard_rounded, Color(0xFFD5AE62), 'Coins & rewards',
      'With Pro, finish a task or a habit to get 5 Coins, then redeem them for goods.',
      ['Up to 350 Coins a month from tasks and habits', 'Coins you do not earn go to the community bank',
       'Reach 350 to claim from the bank, first come, first served',
       'Coins never expire: save them up and redeem when you have enough']),
  _Slide(Icons.calendar_month_rounded, Color(0xFF58BFC2), 'Calendar',
      'Your tasks and meetings in one timeline.',
      ['Block time for what matters', 'Connect Google or Outlook', 'Spot clashes before they happen']),
  _Slide(Icons.sticky_note_2_rounded, Color(0xFFD6AD5F), 'Notes',
      'Capture ideas the moment you have them.',
      ['Quick notes and checklists', 'Turn a note into a task', 'Import from Apple Notes']),
  _Slide(Icons.flag_rounded, Color(0xFF88B78B), 'Goals',
      'Connect daily work to the bigger picture.',
      ['Set goals with milestones', 'Link tasks to a goal', 'See progress as you go']),
  _Slide(Icons.insights_rounded, Color(0xFFA78AE8), 'Analytics',
      'See where your time and energy really go.',
      ['Completion by quadrant', 'Focus time and peak hours', 'Weekly trends']),
  _Slide(Icons.history_rounded, Color(0xFF858BB8), 'History',
      'Everything you have done, in one place.',
      ['Completed tasks by day', 'Activity log of changes', 'Look back on your week']),
];

class IntroSlidesScreen extends ConsumerStatefulWidget {
  const IntroSlidesScreen({super.key});

  @override
  ConsumerState<IntroSlidesScreen> createState() => _IntroSlidesScreenState();
}

class _IntroSlidesScreenState extends ConsumerState<IntroSlidesScreen> {
  final _page = PageController();
  int _i = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await AppLaunchPrefs.markIntroSeen(ref.read(sharedPreferencesProvider));
    if (mounted) context.go(KaalRoutes.onboard);
  }

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final font = KaalTheme.of(context).fontFamily;
    final last = _i == _slides.length - 1;

    return Stack(
      children: [
        const Positioned.fill(child: WallpaperBackground()),
        Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Center(
              child: FractionallySizedBox(
                widthFactor: 0.88,
                heightFactor: 0.87,
                child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 280),
                  // Liquid glass: clear body, light caught on one corner and the
                  // slide's color pooling in the other. No flat grey fill.
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      stops: const [0, 0.35, 0.7, 1],
                      colors: [
                        Colors.white.withAlpha(0x26),
                        Colors.white.withAlpha(0x05),
                        _slides[_i].color.withAlpha(0x08),
                        _slides[_i].color.withAlpha(0x2E),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: _slides[_i].color.withAlpha(0x55), width: 1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                        child: Row(children: [
                          Text('TaskEra',
                              style: TextStyle(fontFamily: font, fontSize: 15,
                                  fontVariations: const [FontVariation('wght', 700)], color: colors.ink)),
                          const Spacer(),
                          if (!last)
                            GestureDetector(
                              onTap: _finish,
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Text(context.tr('Skip'),
                                    style: TextStyle(fontFamily: font, fontSize: 13, color: colors.ink3)),
                              ),
                            ),
                        ]),
                      ),
                      Expanded(
                        child: PageView.builder(
                          controller: _page,
                          itemCount: _slides.length,
                          onPageChanged: (i) {
                            AnalyticsService.instance.screen(i == 0 ? KaalRoutes.intro : '${KaalRoutes.intro}/${i + 1}');
                            setState(() => _i = i);
                          },
                          itemBuilder: (_, i) => _SlideView(_slides[i], index: i, colors: colors, font: font),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                        child: Row(children: [
                          for (var d = 0; d < _slides.length; d++)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: d == _i ? 18 : 6, height: 6,
                              margin: const EdgeInsets.only(right: 5),
                              decoration: BoxDecoration(
                                color: d == _i ? KaalColors.acc : colors.bdr0,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          const Spacer(),
                          GestureDetector(
                            onTap: last
                                ? _finish
                                : () => _page.nextPage(
                                    duration: const Duration(milliseconds: 280), curve: Curves.easeOut),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
                              decoration: BoxDecoration(
                                color: KaalColors.acc,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(context.tr(last ? 'Get started' : 'Next'),
                                  style: TextStyle(fontFamily: font, fontSize: 14,
                                      fontVariations: const [FontVariation('wght', 600)], color: Colors.white)),
                            ),
                          ),
                        ]),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SlideView extends StatelessWidget {
  final _Slide s;
  final int index;
  final KaalColors colors;
  final String font;
  const _SlideView(this.s, {required this.index, required this.colors, required this.font});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr(s.title),
              style: TextStyle(fontFamily: font, fontSize: 28, height: 1.15,
                  fontVariations: const [FontVariation('wght', 700)], color: colors.ink)),
          const SizedBox(height: 10),
          Text(context.tr(s.body),
              style: TextStyle(fontFamily: font, fontSize: 15, height: 1.45, color: colors.ink2)),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(width: 1, color: s.color.withAlpha(0x66)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final p in s.points)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(children: [
                      Icon(Icons.check_circle_rounded, size: 16, color: s.color),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(context.tr(p),
                            style: TextStyle(fontFamily: font, fontSize: 13.5, height: 1.3, color: colors.ink)),
                      ),
                    ]),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          slidePreview(context, index, s.color),
        ],
      ),
    );
  }
}
