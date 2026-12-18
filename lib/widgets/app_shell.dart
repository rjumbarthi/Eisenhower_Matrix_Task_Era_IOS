import 'package:flutter/material.dart';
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
import 'kaal_top_bar.dart';
import 'guided_tour.dart' show kFocusVisitedKey, shouldShowFocusDiscovery;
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

  const AppShell({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.topBar,
    this.leading,
    this.actions = const [],
  });

  // Floating bottom-nav content height (must match _NavShell._kNavContentHeight).
  static const _kNavContentHeight = 50.0;

  // Returns the Focus icon leading: accent (non-tappable) on Focus itself,
  // blue shortcut on other main tabs, null on utility routes.
  Widget? _focusLeading(BuildContext context) {
    if (leading != null) return leading;
    final loc = GoRouterState.of(context).matchedLocation;
    if (loc == '/focus' || loc.startsWith('/focus/')) {
      // On the Focus screen — show icon as active visual identifier
      return SizedBox(
        width: 42, height: 42,
        child: Center(
          child: SvgPicture.asset(
            'assets/icons/focus_nav.svg',
            width: 24, height: 24,
            colorFilter: const ColorFilter.mode(KaalColors.acc, BlendMode.srcIn),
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

  Widget _contentColumn(BuildContext context, KaalColors colors) {
    // Reserve the nav's full footprint (system gesture inset + nav height) below
    // the body so no screen's content or buttons sit under the floating nav.
    // removeBottom stops inner screens from *also* adding the system inset as
    // scroll padding — that would double the gap. The wallpaper still renders
    // full-bleed behind the nav (it's a separate Positioned.fill layer).
    final navReserve = MediaQuery.viewPaddingOf(context).bottom + _kNavContentHeight;
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        topBar ?? KaalTopBar(title: title, subtitle: subtitle, actions: actions, leading: _focusLeading(context)),
        Expanded(
          child: ColoredBox(
            color: colors.bg,
            child: Padding(
              padding: EdgeInsets.only(bottom: navReserve),
              child: MediaQuery.removePadding(
                context: context,
                removeBottom: true,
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
          constraints: const BoxConstraints(maxWidth: 480),
          child: column,
        ),
      );
    }
    return column;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors   = KaalTheme.of(context).colors;
    final settings  = ref.watch(kaalSettingsProvider);
    final wallpaper = settings.wallpaper;
    final dim       = settings.wallpaperDim;

    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ));

    return Stack(
      children: [
        Positioned.fill(child: WallpaperBackground(wallpaper: wallpaper, dim: dim)),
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

// Focus shortcut button shown top-left on main tab screens.
class FocusTopBtn extends ConsumerWidget {
  final bool? showDiscovery;
  const FocusTopBtn({super.key, this.showDiscovery});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = KaalTheme.of(context).colors;
    final prefs = ref.read(sharedPreferencesProvider);
    final showHint = showDiscovery ?? shouldShowFocusDiscovery(prefs);
    return GestureDetector(
      onTap: () {
        prefs.setBool(kFocusVisitedKey, true);
        context.go(KaalRoutes.focus);
      },
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 42, height: 42,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            SvgPicture.asset(
              'assets/icons/focus_nav.svg',
              width: 24, height: 24,
              colorFilter: ColorFilter.mode(colors.ink2, BlendMode.srcIn),
            ),
            if (showHint)
              Positioned(
                left: -4,
                top: 42,
                width: 224,
                child: IgnorePointer(
                  child: Material(
                    color: colors.surf,
                    elevation: 8,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Text(
                        'Tap Focus for your next task, goals, and progress dashboard.',
                        style: TextStyle(
                          fontFamily: KaalTheme.of(context).fontFamily,
                          fontSize: 12,
                          height: 1.3,
                          color: colors.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
