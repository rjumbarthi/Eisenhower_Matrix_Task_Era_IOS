import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../routing/routes.dart';
import '../../settings/app_launch_prefs.dart';
import '../../settings/kaal_settings.dart';
import '../../settings/prefs_provider.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';

// Screen: p-quote — Quote Splash
//
// Full-screen black (overrides the wallpaper — this is the only screen that does).
// Tap anywhere or wait 3.2 s to advance to the correct next screen.
// Progress bar animates linearly over 3.2 s.

// Mirrors the prototype's `quotes` array (kaal-prototype.html) — one is picked
// at random each time the splash shows, instead of a single fixed quote.
class _SplashQuote {
  final String main;
  final String sub;
  const _SplashQuote(this.main, this.sub);
}

const _quotes = <_SplashQuote>[
  _SplashQuote(
    '"Q1 tasks often exist because Q2 was ignored earlier."',
    'Didn’t prepare → deadline panic\nDidn’t plan → now a crisis\nQ1 is often a consequence of poor Q2.',
  ),
  _SplashQuote(
    '"If it’s urgent, it must be important." Wrong.',
    'Urgency ≠ Importance.\nMost Q1 crises are neglected Q2 work in disguise.',
  ),
  _SplashQuote(
    '"The goal isn’t to manage the fire. It’s to prevent it from starting."',
    'If your day is full of Q1\nyou’ve been ignoring Q2.\nPrioritise what matters before it becomes urgent.',
  ),
  _SplashQuote(
    '"Didn’t plan this week? Q1 will plan it for you."',
    'Neglecting Q2 creates urgency everywhere.\nThe calendar fills with fire.\nAnd the important work never gets done.',
  ),
  _SplashQuote(
    '"What would you do if you weren’t afraid?"',
    'Most important work lives in Q2.\nNo deadline. No pressure. No one forcing you.\nJust you and the question: is this worth doing?',
  ),
];

class QuoteSplashScreen extends ConsumerStatefulWidget {
  const QuoteSplashScreen({super.key});

  @override
  ConsumerState<QuoteSplashScreen> createState() => _QuoteSplashScreenState();
}

class _QuoteSplashScreenState extends ConsumerState<QuoteSplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _progress;
  late final _SplashQuote _quote = _quotes[Random().nextInt(_quotes.length)];

  @override
  void initState() {
    super.initState();
    _progress = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    );

    final showSplash = ref.read(kaalSettingsProvider).sw('quoteSplash');
    if (!showSplash) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _advance();
      });
    } else {
      _progress.forward();
      _progress.addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          _advance();
        }
      });
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _advance() {
    if (!mounted) return;
    final prefs = ref.read(sharedPreferencesProvider);
    final isSignedIn = Supabase.instance.client.auth.currentUser != null;
    // Flow: splash → sign in → onboarding → focus. Unauthenticated users sign in
    // FIRST; onboarding runs only after they're authenticated (or chose skip).
    if (!(AppLaunchPrefs.skipAuth(prefs) || isSignedIn)) {
      context.go(KaalRoutes.signin);
      return;
    }
    if (!AppLaunchPrefs.onboardingDone(prefs)) {
      context.go(KaalRoutes.onboard);
      return;
    }
    // End-of-day reflection is NEVER shown on app open — it appears only when
    // the user exits the app (double-back) after their chosen EOD time. See the
    // exit handler in app_router.dart (_RouterShell).
    context.go(KaalRoutes.focus);
  }

  void _skip() => _advance();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _skip,
      behavior: HitTestBehavior.opaque,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Center(
          child: SingleChildScrollView(
          child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // ── Logo ───────────────────────────────────────────────────
              Container(
                width: 72,
                height: 72,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: const BoxDecoration(shape: BoxShape.circle),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  'assets/logo/taskera_icon_glass.png',
                  fit: BoxFit.cover,
                ),
              ),

              // ── "Kaal" wordmark ────────────────────────────────────────
              Text(
                'TaskEra',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: KaalTheme.of(context).type.numberFontFamily,
                  fontVariations: const [FontVariation('wght', 500)],
                  fontSize: 19,
                  color: const Color(0xE0FFFFFF), // rgba(255,255,255,.88)
                  height: 1,
                ),
              ),
              SizedBox(height: 2),

              // ── "FOCUS & TASK PLANNER" ─────────────────────────────────
              Text(
                'FOCUS & TASK PLANNER',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily,
                  fontSize: 11,
                  color: Color(0x33FFFFFF), // rgba(255,255,255,.20)
                  letterSpacing: 0.5,
                ),
              ),
              SizedBox(height: 20),

              // ── "ON PRIORITIES" ────────────────────────────────────────
              Text(
                'ON PRIORITIES',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: Color(0x2EFFFFFF), // rgba(255,255,255,.18)
                  letterSpacing: 0.7,
                ),
              ),
              SizedBox(height: 11),

              // ── Accent underline ───────────────────────────────────────
              Container(
                width: 22,
                height: 2,
                decoration: BoxDecoration(
                  color: KaalColors.acc,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
              SizedBox(height: 14),

              // ── Quote main ─────────────────────────────────────────────
              // font-variation-settings:"opsz" 72,"SOFT" 50 from CSS
              Text(
                _quote.main,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: KaalTheme.of(context).type.numberFontFamily,
                  fontVariations: [
                    FontVariation('wght', 500),
                    FontVariation('opsz', 72),
                    FontVariation('SOFT', 50),
                  ],
                  fontSize: 19,
                  color: Colors.white,
                  height: 1.48,
                  letterSpacing: -0.3,
                ),
              ),
              SizedBox(height: 9),

              // ── Quote subtitle ─────────────────────────────────────────
              Text(
                _quote.sub,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily,
                  fontSize: 13,
                  color: Color(0x5CFFFFFF), // rgba(255,255,255,.36)
                  height: 1.6,
                ),
              ),
              SizedBox(height: 18),

              // ── Progress bar ───────────────────────────────────────────
              // 170×2 px, track rgba(255,255,255,.10), fill accent, animates
              // linearly over 3200 ms.
              SizedBox(
                width: 170,
                height: 2,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(1),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const ColoredBox(color: Color(0x1AFFFFFF)), // track
                      AnimatedBuilder(
                        animation: _progress,
                        builder: (context, child) => FractionallySizedBox(
                          widthFactor: _progress.value,
                          alignment: Alignment.centerLeft,
                          child: child,
                        ),
                        child: const ColoredBox(color: KaalColors.acc),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 10),

              // ── "Opening app…" ─────────────────────────────────────────
              Text(
                'Opening app…',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily,
                  fontSize: 11,
                  color: Color(0x1FFFFFFF), // rgba(255,255,255,.12)
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
          ),
          ),
          ),
        ),
      ),
    );
  }
}
