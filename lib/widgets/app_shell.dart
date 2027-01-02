import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import '../l10n/now.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../routing/routes.dart';
import '../settings/kaal_settings.dart';
import '../settings/prefs_provider.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';
import '../util/platform_layout.dart';
import 'kaal_bottom_nav.dart' show KaalDesktopFrame;
import 'kaal_top_bar.dart';
import 'guided_tour.dart' show kFocusVisitedKey;
import 'wallpaper_background.dart';

// Root chrome for every full-tab screen.
// Stack layout: wallpaper (full-bleed) → Scaffold → top bar + body.
// Bottom nav is rendered globally by _NavShell in app_router.dart.
// Desktop: content centered at maxWidth 480; wallpaper bleeds left/right.
// Mobile:  content fills full screen width; no centering constraint.
class AppShell extends ConsumerWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget body;
  final Widget? topBar; // replaces the standard top bar
  final Widget? leading; // overrides the auto-injected Focus button
  final double bottomPadding; // gap between the subtitle and the screen content

  const AppShell({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.topBar,
    this.leading,
    this.bottomPadding = 4,
    this.actions = const [],
  });

  // Floating bottom-nav content height (must match _NavShell._kNavContentHeight).
  static const _kNavContentHeight = 50.0;

  // Returns the Focus icon leading: accent (non-tappable) on Focus itself,
  // blue shortcut on other main tabs, null on utility routes.
  Widget? _focusLeading(BuildContext context) {
    if (leading != null) return leading;
    if (isWideDesktop(context)) return null; // the sidebar has Focus
    final loc = GoRouterState.of(context).matchedLocation;
    if (loc == '/focus' || loc.startsWith('/focus/')) {
      // On the Focus screen — show icon as active visual identifier
      return SizedBox(
        width: 42, height: 42,
        child: Center(
          // Down a little: the eye lines it up with the title's small letters, not its capital.
          child: Transform.translate(
            offset: const Offset(0, 2),
            child: SvgPicture.asset(
            'assets/icons/focus_nav.svg',
            width: 24, height: 24,
            colorFilter: const ColorFilter.mode(KaalColors.acc, BlendMode.srcIn),
          ),
          ),
        ),
      );
    }
    if (loc.startsWith('/settings') || loc.startsWith('/profile') ||
        loc.startsWith('/search') || loc.startsWith('/onboard') ||
        loc.startsWith('/look') || loc.startsWith('/signin') ||
        loc.startsWith('/signup') || loc.startsWith('/quote') ||
        loc.startsWith('/paywall')) return null;
    return FocusTopBtn();
  }

  /// Screens that scroll on behind the glass nav bar, so it shows through. Each
  /// adds `MediaQuery.paddingOf(context).bottom` to its scroll padding.
  static bool _scrollsUnderNav(String path) =>
      const {
        '/focus', '/tasks', '/habits', '/cal', '/inbox', '/notes',
        '/focus/goals', '/focus/focuslist',
      }.contains(path) ||
      path.startsWith('/tasks/quad/');

  Widget _contentColumn(BuildContext context, KaalColors colors) {
    // Reserve the nav's full footprint (system gesture inset + nav height) below
    // the body so no screen's content or buttons sit under the floating nav.
    // removeBottom stops inner screens from *also* adding the system inset as
    // scroll padding — that would double the gap. The wallpaper still renders
    // full-bleed behind the nav (it's a separate Positioned.fill layer).
    final wide = isWideDesktop(context);
    final navReserve = wide ? 0.0 : MediaQuery.viewPaddingOf(context).bottom + _kNavContentHeight;
    final underNav = _scrollsUnderNav(
        GoRouter.of(context).routerDelegate.currentConfiguration.last.matchedLocation);
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        topBar ?? KaalTopBar(title: title, subtitle: subtitle, actions: actions, leading: _focusLeading(context), bottomPadding: bottomPadding),
        Expanded(
          child: ColoredBox(
            color: colors.bg,
            child: Padding(
              padding: EdgeInsets.only(bottom: underNav ? 0 : navReserve),
              child: MediaQuery.removePadding(
                context: context,
                removeBottom: !underNav,
                child: body,
              ),
            ),
          ),
        ),
      ],
    );
    if (isCenteredLayout) {
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 860 : 480),
          child: column,
        ),
      );
    }
    return column;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors   = KaalTheme.of(context).colors;
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ));

    return Stack(
      children: [
        // The desktop frame paints one background under the sidebar and content.
        if (context.findAncestorWidgetOfExactType<KaalDesktopFrame>() == null)
          const Positioned.fill(child: AppBackground()),
        Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            top: false,
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxHeight < 80) return const SizedBox.expand();
                return _contentColumn(context, colors);
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// The intro slides' background is the default on Glass; Settings → Display can
/// switch it off, and a chosen wallpaper or dim still applies.
class AppBackground extends ConsumerWidget {
  const AppBackground({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(kaalSettingsProvider);
    final dim = settings.wallpaperDim;
    return settings.sw('slidesBg') && KaalTheme.of(context).mode == KaalThemeMode.glass
        ? _SlidesBackground(
            wallpaper: settings.wallpaper,
            dim: settings.dimGlass == KaalSettingsState.defaultDimGlass ? null : dim)
        : WallpaperBackground(wallpaper: settings.wallpaper, dim: dim);
  }
}

/// The intro slides' look: the default wallpaper, blurred, under their glass
/// gradient. Temporary, for comparing with the chosen wallpaper.
class _SlidesBackground extends StatelessWidget {
  final KaalWallpaper wallpaper;
  final double? dim;
  const _SlidesBackground({required this.wallpaper, this.dim});

  @override
  Widget build(BuildContext context) {
    final accent = KaalTheme.of(context).colors.accent;
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30, tileMode: TileMode.clamp),
          child: WallpaperBackground(wallpaper: wallpaper, dim: dim),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              stops: const [0, 0.35, 0.7, 1],
              colors: [
                Colors.white.withAlpha(0x26),
                Colors.white.withAlpha(0x05),
                accent.withAlpha(0x08),
                accent.withAlpha(0x2E),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// Focus shortcut button shown top-left on main tab screens.
class FocusTopBtn extends ConsumerWidget {
  const FocusTopBtn({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = KaalTheme.of(context).colors;
    return Semantics(button: true, label: trNow('Focus'), child: GestureDetector(
      onTap: () {
        ref.read(sharedPreferencesProvider).setBool(kFocusVisitedKey, true);
        context.go(KaalRoutes.focus);
      },
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 42, height: 42,
        child: Center(
          // Down a little: the eye lines it up with the title's small letters, not its capital.
          child: Transform.translate(
            offset: const Offset(0, 2),
            child: SvgPicture.asset(
            'assets/icons/focus_nav.svg',
            width: 24, height: 24,
            colorFilter: ColorFilter.mode(colors.ink2, BlendMode.srcIn),
          ),
          ),
        ),
      ),
    ));
  }
}
