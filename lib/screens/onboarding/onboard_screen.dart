import 'dart:ui' show ImageFilter;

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
import '../../widgets/wallpaper_background.dart';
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

  // Completes onboarding and hands off to the paywall (the relocated upsell).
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
    if (!mounted) return;
    // Go straight to the app — users explore with demo data first.
    // The paywall is offered later from within the app.
    context.go(KaalRoutes.tasks);
  }

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final safeTop = MediaQuery.of(context).padding.top;
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    // The blur and dim are for the wallpaper; on solid themes they only grey it out.
    final glass = KaalTheme.of(context).mode == KaalThemeMode.glass;

    return Stack(
      children: [
        const Positioned.fill(child: WallpaperBackground()),
        Scaffold(
          backgroundColor: Colors.transparent,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: safeTop),
              Expanded(
                child: ClipRect(
                  child: BackdropFilter(
                    enabled: glass, // same tree either way, so the scroll position stays
                    filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: Container(
                      color: glass ? const Color(0x33000000) : Colors.transparent,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
                        child: _content(colors),
                      ),
                    ),
                  ),
                ),
              ),
              // Pinned bottom action bar — Start (saves) + Skip (no save).
              _ActionBar(
                saving: _saving,
                onStart: () => _complete(savePrefs: true),
                onSkip: () => _complete(savePrefs: false),
                safeBottom: safeBottom,
                colors: colors,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _content(KaalColors colors) {
    final l = AppL10n.of(context);
    final s = ref.watch(kaalSettingsProvider);
    final n = ref.read(kaalSettingsProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Who are you ───────────────────────────────────────────────────
        _SectionHeader(l.whoAreYou, colors, sub: l.whoSub),
        SizedBox(height: 10),
        for (var i = 0; i < _roleEmoji.length; i++) ...[
          if (i > 0) SizedBox(height: 6),
          _ObOpt(emoji: _roleEmoji[i], title: l.roleOpts[i].$1, subtitle: l.roleOpts[i].$2,
              selected: _role == i, onTap: () => setState(() => _role = i), colors: colors),
        ],
        SizedBox(height: 22),

        // ── Focus style ───────────────────────────────────────────────────
        _SectionHeader(l.focusStyleTitle, colors, sub: l.focusStyleSub),
        SizedBox(height: 10),
        for (var i = 0; i < _focusEmoji.length; i++) ...[
          if (i > 0) SizedBox(height: 6),
          _ObOpt(emoji: _focusEmoji[i], title: l.focusOpts[i].$1, subtitle: l.focusOpts[i].$2,
              selected: _focus == i, onTap: () => setState(() => _focus = i), colors: colors),
        ],
        SizedBox(height: 22),

        // ── Peak hours ────────────────────────────────────────────────────
        _SectionHeader(l.peakHoursTitle, colors, sub: l.peakHoursSub),
        SizedBox(height: 10),
        for (var i = 0; i < _peakEmoji.length; i++) ...[
          if (i > 0) SizedBox(height: 6),
          _ObOpt(emoji: _peakEmoji[i], title: l.peakOpts[i], subtitle: null,
              selected: _peak == i, onTap: () => setState(() => _peak = i), colors: colors),
        ],
        SizedBox(height: 22),

        // ── Handedness ────────────────────────────────────────────────────
        _SectionHeader(trNow("Which hand do you use?"), colors, sub: trNow("Checkboxes sit on that side. Change it anytime in Settings.")),
        SizedBox(height: 10),
        _ObOpt(emoji: '🫱', title: trNow("Right-handed"), subtitle: null,
            selected: !s.sw('leftHanded'), onTap: () => n.toggle('leftHanded', false), colors: colors),
        SizedBox(height: 6),
        _ObOpt(emoji: '🫲', title: trNow("Left-handed"), subtitle: null,
            selected: s.sw('leftHanded'), onTap: () => n.toggle('leftHanded', true), colors: colors),
        SizedBox(height: 22),

        // ── Appearance ────────────────────────────────────────────────────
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
        SizedBox(height: 22),

        // ── Age / terms consent ───────────────────────────────────────────
        Text.rich(
          TextSpan(
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 10, color: colors.ink3, height: 1.6),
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
      ],
    );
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

// ── Bottom action bar ───────────────────────────────────────────────────────

class _ActionBar extends StatelessWidget {
  final bool saving;
  final VoidCallback onStart;
  final VoidCallback onSkip;
  final double safeBottom;
  final KaalColors colors;
  const _ActionBar({
    required this.saving,
    required this.onStart,
    required this.onSkip,
    required this.safeBottom,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, safeBottom + 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: saving ? null : onStart,
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: KaalColors.acc,
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [BoxShadow(color: Color(0x4D0A84FF), blurRadius: 14, offset: Offset(0, 3))],
              ),
              child: saving
                  ? SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(AppL10n.of(context).startUsing, style: TextStyle(
                      fontFamily: KaalTheme.of(context).fontFamily, fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
            ),
          ),
          SizedBox(height: 8),
          GestureDetector(
            onTap: saving ? null : onSkip,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(AppL10n.of(context).skipForNow, style: TextStyle(
                fontFamily: KaalTheme.of(context).fontFamily, fontSize: 12, fontWeight: FontWeight.w600, color: colors.ink3)),
            ),
          ),
        ],
      ),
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
    return GestureDetector(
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
    );
  }
}
