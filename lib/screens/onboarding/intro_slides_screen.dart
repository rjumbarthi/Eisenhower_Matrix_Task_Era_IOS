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
import 'slide_card.dart';
import 'slide_previews.dart';

/// First-install feature slides, shown once.
/// Flow: Language → Sign in / up → Slides → guided tour → Onboarding → Tasks tab → first task.
// Six slides, some covering two features. [previews] are `slidePreview` indexes.
class _Slide {
  final IconData icon;
  final Color color;
  final List<String> titles, bodies, points;
  final List<int> previews;
  const _Slide(this.icon, this.color, this.titles, this.bodies, this.points, this.previews);
}

const _slides = [
  _Slide(Icons.grid_view_rounded, Color(0xFF7C83F7), ['Tasks'],
      ['Sort every task by what matters: Do, Schedule, Delegate, Eliminate.'],
      ['Four quadrants on the Tasks tab', 'Due dates, labels and checklists', 'Swipe to finish or move a task'],
      [0]),
  _Slide(Icons.bolt_rounded, Color(0xFFF2A45E), ['Do This Task Now'],
      ['One card that always shows the single next thing to do.'],
      ['Picked from your most urgent work', 'Start a focus timer in one tap', 'Also on your lock screen and widgets'],
      [1]),
  _Slide(Icons.favorite_rounded, Color(0xFFE87998), ['Habits', 'Goals'],
      ['Build routines that stick, one check-in a day.', 'Connect daily work to the bigger picture.'],
      ['Daily or weekly habits', 'Streaks that keep you going', 'Reminders at the time you choose',
       'Set goals with milestones', 'Link tasks to a goal', 'See progress as you go'],
      [2, 6]),
  _Slide(Icons.card_giftcard_rounded, Color(0xFFD5AE62), ['Coins & rewards'],
      ['With Pro, finish a task or a habit to get 5 Coins, then redeem them for goods.'],
      ['Up to 350 Coins a month from tasks and habits', 'Coins you do not earn go to the community bank',
       'Reach 350 to claim from the bank, first come, first served',
       'Coins never expire: save them up and redeem when you have enough'],
      [3]),
  _Slide(Icons.calendar_month_rounded, Color(0xFF58BFC2), ['Calendar', 'Notes'],
      ['Your tasks and meetings in one timeline.', 'Capture ideas the moment you have them.'],
      ['Block time for what matters', 'Connect Google or Outlook', 'Spot clashes before they happen',
       'Quick notes and checklists', 'Turn a note into a task', 'Import from Apple Notes'],
      [4, 5]),
  _Slide(Icons.insights_rounded, Color(0xFFA78AE8), ['Analytics', 'History'],
      ['See where your time and energy really go.', 'Everything you have done, in one place.'],
      ['Completion by quadrant', 'Focus time and peak hours', 'Weekly trends',
       'Completed tasks by day', 'Activity log of changes', 'Look back on your week'],
      [7, 8]),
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

    return SlideCard(
      color: _slides[_i].color,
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
              Semantics(button: true, child: GestureDetector(
                onTap: _finish,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Text(context.tr('Skip'),
                      style: TextStyle(fontFamily: font, fontSize: 13, color: colors.ink3)),
                ),
              )),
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
            itemBuilder: (_, i) => _SlideView(_slides[i], colors: colors, font: font),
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
            Semantics(button: true, child: GestureDetector(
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
            )),
          ]),
        ),
      ],
    ),
    );
  }
}

class _SlideView extends StatelessWidget {
  final _Slide s;
  final KaalColors colors;
  final String font;
  const _SlideView(this.s, {required this.colors, required this.font});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.titles.map(context.tr).join(' & '),
              style: TextStyle(fontFamily: font, fontSize: 28, height: 1.15,
                  fontVariations: const [FontVariation('wght', 700)], color: colors.ink)),
          const SizedBox(height: 10),
          Text(s.bodies.map(context.tr).join(' '),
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
          for (final preview in s.previews) ...[
            slidePreview(context, preview, s.color),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}
