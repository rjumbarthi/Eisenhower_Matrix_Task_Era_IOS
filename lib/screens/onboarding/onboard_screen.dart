import 'dart:ui' show ImageFilter;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/database.dart';
import '../../data/providers/database_provider.dart';
import '../../l10n/app_l10n.dart';
import '../../l10n/onboarding_strings.dart';
import '../../routing/routes.dart';
import '../../services/analytics_service.dart';
import '../../settings/app_launch_prefs.dart';
import '../../settings/kaal_settings.dart';
import '../../settings/prefs_provider.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/appearance_controls.dart';
import '../../widgets/wallpaper_background.dart';

// Single-screen onboarding — every persona option (who, focus style,
// peak hours, first task) stacked on one scrollable page with a Skip. Age/Terms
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
  int? _quadrant;
  bool _saving = false;
  final _taskCtrl = TextEditingController();

  // Emojis only — titles/subtitles are localized (OnboardingStrings).
  static const _roleEmoji  = ['💼', '📚', '🚀', '⚡', '💪'];
  static const _focusEmoji = ['🎯', '🍅', '✅', '🌊'];
  static const _peakEmoji  = ['🌅', '☀️', '🌤', '🌙'];
  static const _quadColors = [
    (bg: Color(0x1AF25022), border: Color(0x40F25022), color: KaalColors.q1),
    (bg: Color(0x1A7FBA00), border: Color(0x407FBA00), color: KaalColors.q2),
    (bg: Color(0x1400A4EF), border: Color(0x3300A4EF), color: KaalColors.q3),
    (bg: Color(0x14FFB900), border: Color(0x33FFB900), color: KaalColors.q4),
  ];

  ({String label, String sub, Color bg, Color border, Color color}) _quad(int i) {
    final t = AppL10n.of(context).quadOpts[i];
    final c = _quadColors[i];
    return (label: t.$1, sub: t.$2, bg: c.bg, border: c.border, color: c.color);
  }

  @override
  void dispose() {
    _taskCtrl.dispose();
    super.dispose();
  }

  // Completes onboarding and hands off to the paywall (the relocated upsell).
  // [savePrefs] persists the persona answers + first task; Skip passes false.
  Future<void> _complete({required bool savePrefs}) async {
    if (_saving) return;
    setState(() => _saving = true);
    final prefs = ref.read(sharedPreferencesProvider);

    if (savePrefs) {
      if (_role != null)     await prefs.setInt('kaal.onboard.role',       _role!);
      if (_focus != null)    await prefs.setInt('kaal.onboard.focusStyle', _focus!);
      if (_peak != null)     await prefs.setInt('kaal.onboard.peakHours',  _peak!);
      if (_quadrant != null) await prefs.setInt('kaal.onboard.quadrant',   _quadrant!);
      final taskText = _taskCtrl.text.trim();
      if (taskText.isNotEmpty) {
        final quad = (_quadrant ?? 1) + 1; // picker 0–3 → Q1–Q4; default Q2
        await ref.read(appDatabaseProvider).tasksDao.insertTask(
              TasksCompanion(title: Value(taskText), quadrant: Value(quad)),
            );
      }
    }

    await AppLaunchPrefs.completeOnboarding(prefs);
    AnalyticsService.instance.capture('onboard_completed', props: {'skipped': !savePrefs});
    if (!mounted) return;
    // Account next, then the Pro prompt. The paywall reads the skipAuth flag to
    // decide mandatory (local-storage users) vs optional (signed-up users).
    final hasAccount = Supabase.instance.client.auth.currentUser != null;
    context.go(hasAccount || AppLaunchPrefs.skipAuth(prefs)
        ? '${KaalRoutes.paywall}?from=onboard'
        : KaalRoutes.signup);
  }

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final safeTop = MediaQuery.of(context).padding.top;
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;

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
                    filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: Container(
                      color: const Color(0x33000000),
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

  Widget _lookControls(KaalColors colors) {
    final s = ref.watch(kaalSettingsProvider);
    final n = ref.read(kaalSettingsProvider.notifier);
    final l = AppL10n.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      VtRow(label: l.themeAndAppearance, options: kThemeOptions, selected: s.theme, colors: colors, onTap: n.setTheme),
      if (KaalTheme.of(context).mode == KaalThemeMode.glass)
        WallpaperPicker(selected: s.wallpaperIndex, onTap: n.setWallpaper, colors: colors),
      DimSliderRow(value: s.appBrightness, colors: colors, onChanged: n.setAppBrightness, lowGlyph: '○', highGlyph: '☀'),
      // Same six fonts as Settings, split 3 + 3 so the names fit.
      VtRow(label: l.fontStyle, options: const ['System', 'Serif', 'Rounded'],
          selected: s.font, colors: colors, onTap: n.setFont),
      VtRow(options: const ['Mono', 'Caveat Brush', 'Finger Paint'],
          selected: s.font - 3, colors: colors, onTap: (i) => n.setFont(i + 3)),
      VtRow(label: l.fontSizeLabel, options: const ['Sm', 'Md', 'Lg', 'XL'],
          selected: s.fontSize, colors: colors, onTap: n.setFontSize),
      AccentSwatches(selected: s.accent, onTap: n.setAccent, colors: colors),
      VtRow(label: 'Text style', options: const ['Colored text', 'Plain text'],
          selected: s.sw('plainText') ? 1 : 0, colors: colors, onTap: (i) => n.toggle('plainText', i == 1)),
    ]);
  }

  Widget _content(KaalColors colors) {
    final l = AppL10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Header ────────────────────────────────────────────────────────
        Text(
          l.welcomeTitle,
          style: TextStyle(
            fontFamily: KaalTheme.of(context).fontFamily,
            fontVariations: const [FontVariation('wght', 700)],
            fontSize: 26,
            color: colors.ink,
            height: 1.15,
          ),
        ),
        SizedBox(height: 6),
        Text(
          l.welcomeSub,
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink3, height: 1.5),
        ),
        SizedBox(height: 22),

        // ── Make it yours — applies live, all of it lives on in Settings ──
        _SectionHeader(context.tr('Make it yours'), colors,
            sub: context.tr('Pick a look. You can change it anytime in Settings → Display.')),
        SizedBox(height: 4),
        _lookControls(colors),
        SizedBox(height: 22),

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

        // ── First task ────────────────────────────────────────────────────
        _SectionHeader(l.firstTaskTitle, colors, sub: l.firstTaskSub),
        SizedBox(height: 10),
        TextField(
          controller: _taskCtrl,
          style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink),
          decoration: InputDecoration(
            hintText: l.firstTaskHint,
            hintStyle: TextStyle(fontSize: 13, color: colors.ink3),
            filled: true,
            fillColor: colors.surf2,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(11),
                borderSide: BorderSide(width: 1.5, color: colors.bdr2)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11),
                borderSide: BorderSide(width: 1.5, color: colors.bdr2)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11),
                borderSide: const BorderSide(width: 1.5, color: KaalColors.acc)),
          ),
        ),
        SizedBox(height: 8),
        Text(l.whichQuadrant,
            style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3)),
        SizedBox(height: 6),
        Row(children: [
          Expanded(child: _QuadBtn(quad: _quad(0), selected: _quadrant == 0, onTap: () => setState(() => _quadrant = 0))),
          SizedBox(width: 6),
          Expanded(child: _QuadBtn(quad: _quad(1), selected: _quadrant == 1, onTap: () => setState(() => _quadrant = 1))),
        ]),
        SizedBox(height: 6),
        Row(children: [
          Expanded(child: _QuadBtn(quad: _quad(2), selected: _quadrant == 2, onTap: () => setState(() => _quadrant = 2))),
          SizedBox(width: 6),
          Expanded(child: _QuadBtn(quad: _quad(3), selected: _quadrant == 3, onTap: () => setState(() => _quadrant = 3))),
        ]),
        SizedBox(height: 20),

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
          color: selected ? KaalColors.accBg : Colors.transparent,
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

// ── Quadrant button ─────────────────────────────────────────────────────────

class _QuadBtn extends StatelessWidget {
  final ({String label, String sub, Color bg, Color border, Color color}) quad;
  final bool selected;
  final VoidCallback onTap;
  const _QuadBtn({required this.quad, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? quad.bg.withValues(alpha: 0.25) : quad.bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(width: 1.5, color: selected ? quad.color : quad.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(quad.label, textAlign: TextAlign.center, style: TextStyle(
                fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, fontWeight: FontWeight.w700, color: colors.textOrPlain(quad.color))),
            SizedBox(height: 2),
            Text(quad.sub, textAlign: TextAlign.center, style: TextStyle(
                fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, color: Color(0xFF7A7A86))),
          ],
        ),
      ),
    );
  }
}
