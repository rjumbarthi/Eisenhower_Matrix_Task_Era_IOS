import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_l10n.dart';
import '../../l10n/onboarding_strings.dart';
import '../../routing/routes.dart';
import '../../services/analytics_service.dart';
import '../../settings/app_launch_prefs.dart';
import '../../settings/kaal_settings.dart';
import '../../widgets/appearance_controls.dart';
import '../../settings/prefs_provider.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../data/providers/database_provider.dart';
import '../../widgets/guided_tour.dart';
import 'slide_card.dart';
import '../../l10n/now.dart';

// Single-screen onboarding — every persona option (who, focus style,
// peak hours) stacked on one scrollable page with a Skip. Age/Terms
// consent is folded into the primary action. The Pro upsell now lives on the
// PaywallScreen shown right after (mandatory for skip-auth / local-storage
// users, optional for signed-up users — decided there from the skipAuth flag).

class OnboardScreen extends ConsumerStatefulWidget {
  const OnboardScreen({super.key});

  @override
  ConsumerState<OnboardScreen> createState() => _OnboardScreenState();
}

class _OnboardScreenState extends ConsumerState<OnboardScreen> {
  int? _role;
  int? _focus;
  int? _peak;
  bool _saving = false;

  // Emojis only — titles/subtitles are localized (OnboardingStrings).
  static const _roleEmoji  = ['💼', '📚', '🚀', '⚡', '💪'];
  static const _focusEmoji = ['🎯', '🍅', '✅', '🌊'];
  static const _peakEmoji  = ['🌅', '☀️', '🌤', '🌙'];

  @override
  void initState() {
    super.initState();
    // The tour of the real screens comes first, and ends back here.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final prefs = ref.read(sharedPreferencesProvider);
      if (mounted && !tourSeen(prefs)) {
        showFirstRunTour(context, prefs, next: KaalRoutes.onboard);
      }
    });
  }

  static const _color = Color(0xFF7C83F7);

  // [savePrefs] persists the persona answers; Skip passes false.
  Future<void> _complete({required bool savePrefs}) async {
    if (_saving) return;
    setState(() => _saving = true);
    final prefs = ref.read(sharedPreferencesProvider);

    if (savePrefs) {
      if (_role != null)     await prefs.setInt('kaal.onboard.role',       _role!);
      if (_focus != null)    await prefs.setInt('kaal.onboard.focusStyle', _focus!);
      if (_peak != null)     await prefs.setInt('kaal.onboard.peakHours',  _peak!);
    }

    await AppLaunchPrefs.completeOnboarding(prefs);
    AnalyticsService.instance.capture('onboard_completed', props: {'skipped': !savePrefs});
    final isNew = (await ref.read(appDatabaseProvider).tasksDao.watchAll().first).isEmpty;
    if (!mounted) return;
    final router = GoRouter.of(context);
    router.go(KaalRoutes.tasks);
    // Let a new user see Tasks, then ask for their first one.
    if (isNew) {
      Future.delayed(const Duration(milliseconds: 800), () => router.push(KaalRoutes.firstTask));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final font = KaalTheme.of(context).fontFamily;
    final l = AppL10n.of(context);
    final pages = _pages(colors);

    return Stack(
      children: [
        SlideCard(
          color: _color,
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
                  Semantics(button: true, child: GestureDetector(
                    onTap: () => _complete(savePrefs: false),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(l.skip,
                          style: TextStyle(fontFamily: font, fontSize: 13, color: colors.ink3)),
                    ),
                  )),
                ]),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var p = 0; p < pages.length; p++) ...[
                        if (p > 0) const SizedBox(height: 22),
                        ...pages[p],
                      ],
                    ],
                  ),
                ),
              ),
              // ── Age / terms consent ───────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(fontFamily: font, fontSize: 10, color: colors.ink3, height: 1.5),
                    children: [
                      TextSpan(text: l.consentPre),
                      TextSpan(text: l.termsShort, style: TextStyle(color: colors.textOrPlain(KaalColors.acc2))),
                      TextSpan(text: l.andWord),
                      TextSpan(text: l.privacyPolicy, style: TextStyle(color: colors.textOrPlain(KaalColors.acc2))),
                      TextSpan(text: l.consentPost),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Semantics(button: true, child: GestureDetector(
                  onTap: () => _complete(savePrefs: true),
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    decoration: BoxDecoration(
                        color: KaalColors.acc, borderRadius: BorderRadius.circular(10)),
                    child: Text(l.startUsing,
                        style: TextStyle(fontFamily: font, fontSize: 14,
                            fontVariations: const [FontVariation('wght', 600)], color: Colors.white)),
                  ),
                )),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// One list of widgets per section.
  List<List<Widget>> _pages(KaalColors colors) {
    final l = AppL10n.of(context);
    final s = ref.watch(kaalSettingsProvider);
    final n = ref.read(kaalSettingsProvider.notifier);
    return [
      [
        _SectionHeader(context.tr('Let TaskEra know who you are'), colors, sub: l.whoSub),
        SizedBox(height: 10),
        for (var i = 0; i < _roleEmoji.length; i++) ...[
          if (i > 0) SizedBox(height: 6),
          _ObOpt(emoji: _roleEmoji[i], title: l.roleOpts[i].$1, subtitle: l.roleOpts[i].$2,
              selected: _role == i, onTap: () => setState(() => _role = i), colors: colors),
        ],
      ],
      [
        _SectionHeader(l.focusStyleTitle, colors, sub: l.focusStyleSub),
        SizedBox(height: 10),
        for (var i = 0; i < _focusEmoji.length; i++) ...[
          if (i > 0) SizedBox(height: 6),
          _ObOpt(emoji: _focusEmoji[i], title: l.focusOpts[i].$1, subtitle: l.focusOpts[i].$2,
              selected: _focus == i, onTap: () => setState(() => _focus = i), colors: colors),
        ],
      ],
      [
        _SectionHeader(l.peakHoursTitle, colors, sub: l.peakHoursSub),
        SizedBox(height: 10),
        for (var i = 0; i < _peakEmoji.length; i++) ...[
          if (i > 0) SizedBox(height: 6),
          _ObOpt(emoji: _peakEmoji[i], title: l.peakOpts[i], subtitle: null,
              selected: _peak == i, onTap: () => setState(() => _peak = i), colors: colors),
        ],
      ],
      [
        _SectionHeader(trNow("Which hand do you use?"), colors, sub: trNow("Checkboxes sit on that side. Change it anytime in Settings.")),
        SizedBox(height: 10),
        _ObOpt(emoji: '🫱', title: trNow("Right-handed"), subtitle: null,
            selected: !s.sw('leftHanded'), onTap: () => n.toggle('leftHanded', false), colors: colors),
        SizedBox(height: 6),
        _ObOpt(emoji: '🫲', title: trNow("Left-handed"), subtitle: null,
            selected: s.sw('leftHanded'), onTap: () => n.toggle('leftHanded', true), colors: colors),
      ],
      [
        _SectionHeader(l.themeAndAppearance, colors),
        SizedBox(height: 10),
        VtRow(label: l.themeAndAppearance, options: kThemeOptions, selected: s.theme,
            colors: colors, onTap: (i) => n.setTheme(i), optionFontSize: 13,
            optionFontWeight: FontWeight.w600),
        VtRow(label: l.fontStyle, options: const ['System', 'Serif', 'Rounded'], selected: s.font,
            colors: colors, onTap: n.setFont, optionFontSize: 13,
            optionFontWeight: FontWeight.w600),
        VtRow(options: const ['Mono', 'Caveat Brush', 'Finger Paint'], selected: s.font - 3,
            colors: colors, onTap: (i) => n.setFont(i + 3), optionFontSize: 13,
            optionFontWeight: FontWeight.w600),
      ],
    ];
  }
}

// ── Section header ──────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? sub;
  final KaalColors colors;
  const _SectionHeader(this.title, this.colors, {this.sub});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: TextStyle(
          fontFamily: KaalTheme.of(context).fontFamily, fontVariations: const [FontVariation('wght', 700)],
          fontSize: 18, color: colors.ink, height: 1.2)),
        if (sub != null) ...[
          SizedBox(height: 3),
          Text(sub!, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12, color: colors.ink3, height: 1.4)),
        ],
      ],
    );
  }
}

// ── Option card ─────────────────────────────────────────────────────────────

class _ObOpt extends StatelessWidget {
  final String emoji;
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;
  final KaalColors colors;
  const _ObOpt({
    required this.emoji,
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(button: true, selected: selected, child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? KaalColors.accBg : colors.surf,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(width: 1, color: selected ? KaalColors.acc : colors.bdr),
        ),
        child: Row(children: [
          Text(emoji, style: TextStyle(fontSize: 15)),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(
                    fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, fontWeight: FontWeight.w600, color: colors.ink)),
                if (subtitle != null) ...[
                  SizedBox(height: 1),
                  Text(subtitle!, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3)),
                ],
              ],
            ),
          ),
        ]),
      ),
    ));
  }
}
