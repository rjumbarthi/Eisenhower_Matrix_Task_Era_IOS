import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import '../theme/kaal_theme.dart';

enum KaalWallpaper {
  none,
  aurora3,
  beach,
  nightSky,
  ocean,
  tree,
}

class WallpaperBackground extends StatelessWidget {
  final KaalWallpaper wallpaper;
  final double? dim;

  const WallpaperBackground({
    super.key,
    this.wallpaper = KaalWallpaper.ocean,
    this.dim,
  });

  String? get _assetPath => switch (wallpaper) {
        KaalWallpaper.none     => null,
        KaalWallpaper.aurora3  => 'assets/wallpapers/AURORA.JPG',
        KaalWallpaper.beach    => 'assets/wallpapers/BEACH.JPG',
        KaalWallpaper.nightSky => 'assets/wallpapers/NightSky.JPG',
        KaalWallpaper.ocean    => 'assets/wallpapers/OCEAN.jpg',
        KaalWallpaper.tree     => 'assets/wallpapers/tree.jpg',
      };

  @override
  Widget build(BuildContext context) {
    final theme = KaalTheme.of(context);
    final path = _assetPath;
    // Wallpapers belong to the Glass theme; Dark and Light are solid.
    if (path == null || theme.mode != KaalThemeMode.glass) {
      return ColoredBox(color: theme.colors.appBg);
    }

    final frost = theme.wallpaperFrost.clamp(0.0, 1.0);
    Widget image = Image.asset(
      path,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (context, error, _) =>
          ColoredBox(color: theme.colors.appBg),
    );
    // "Glass opacity" frosts the wallpaper itself: 0 = crisp, 1 = heavy blur.
    // Blur also removes busy detail behind text, which helps legibility.
    final sigma = frost * 5; // subtle frost: max blur kept low so the wallpaper stays recognisable
    if (sigma > 0.1) {
      image = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp),
        child: image,
      );
    }

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [image, _scrim(theme.mode, frost)],
      ),
    );
  }

  // The wallpaper is shared across all three themes; only the scrim differs:
  //   glass → medium dark gradient (balanced depth)
  //   dark  → strong dark gradient (moody; wallpaper barely visible)
  //   light → soft white wash      (airy, bright, hint of wallpaper colour)
  Widget _scrim(KaalThemeMode mode, double frost) {
    // Caller-driven dim (Settings brightness slider): wash white on light,
    // black everywhere else. The range starts at a floor so even the lowest
    // setting keeps text readable (light ink needs a stronger wash), and
    // frosting deepens the tint a little more.
    if (dim != null) {
      final floor = mode == KaalThemeMode.light ? 0.62 : 0.40;
      var op = floor + dim!.clamp(0.0, 1.0) * (0.95 - floor);
      op += (1 - op) * frost * 0.35;
      final base = mode == KaalThemeMode.light
          ? Color.fromRGBO(255, 255, 255, op)
          : Color.fromRGBO(0, 0, 0, op);
      return DecoratedBox(decoration: BoxDecoration(color: base));
    }

    final stops = switch (mode) {
      KaalThemeMode.glass => const [Color(0xCC000000), Color(0xE6000000)],
      KaalThemeMode.dark  => const [Color(0xDE000000), Color(0xF2000000)],
      KaalThemeMode.light => const [Color(0xCCFFFFFF), Color(0xEDFFFFFF)],
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: stops,
        ),
      ),
    );
  }
}
