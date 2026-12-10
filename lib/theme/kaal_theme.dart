import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'kaal_colors.dart';
import 'kaal_motion.dart';
import 'kaal_shape.dart';
import 'kaal_type.dart';

enum KaalThemeMode { glass, dark, light }

final kaalThemeModeProvider = StateProvider<KaalThemeMode>(
  (ref) => KaalThemeMode.glass,
);

class KaalThemeData {
  final KaalColors colors;
  final KaalType type;
  final KaalShape shape;
  final KaalMotion motion;
  final KaalThemeMode mode;
  final String fontFamily;
  final double fontSizeScale;
  // Settings → Display → "Frosted glass": cards blur the wallpaper behind them.
  final bool glassBlur;
  // Settings → Display → "Glass opacity" (0..1): how frosted the wallpaper is.
  final double wallpaperFrost;

  const KaalThemeData({
    required this.colors,
    required this.type,
    required this.shape,
    required this.motion,
    required this.mode,
    this.fontFamily    = 'Inter',
    this.fontSizeScale = 1.0,
    this.glassBlur     = true,
    this.wallpaperFrost = 0.5,
  });

  factory KaalThemeData.fromMode(
    KaalThemeMode mode, {
    Color  accent           = const Color(0xFF0A84FF),
    Color  accent2          = const Color(0xFF409CFF),
    Color  accentBg         = const Color(0x1F0A84FF),
    String fontFamily       = 'Inter',
    String numberFontFamily = 'Fraunces',
    double fontSizeScale    = 1.0,
    // Settings → Display → "Plain text": drop every accent/success/muted text
    // tint in favor of the theme's own ink color (black on light, white on
    // dark/glass) — so no text anywhere reads as colored.
    bool plainText = false,
    // Settings → Display → "Glass opacity" (0..1, 0.5 = designed default).
    double glassOpacity = 0.5,
    // Settings → Display → "High-contrast text".
    bool contrastText = false,
    bool glassBlur = true,
    // Settings → Display → Brightness (0..1, 0 = designed look).
    double brightness = 0.0,
  }) {
    final base = switch (mode) {
      KaalThemeMode.glass => KaalColors.glass,
      KaalThemeMode.dark  => KaalColors.dark,
      KaalThemeMode.light => KaalColors.light,
    };
    final isLight = mode == KaalThemeMode.light;
    // Below 0.5 fades the surface toward fully clear; above 0.5 blends it
    // toward a solid backing (deep tint on dark/glass, white on light) so
    // text gets a steadier background over busy wallpapers.
    final solid = isLight ? const Color(0xF2FFFFFF) : const Color(0xCC111118);
    Color op(Color c) => glassOpacity <= 0.5
        ? c.withValues(alpha: c.a * glassOpacity * 2)
        : Color.lerp(c, solid, (glassOpacity - 0.5) * 2)!;
    final fillScale = glassOpacity <= 0.5 ? glassOpacity * 2 : 1 + (glassOpacity - 0.5) * 6;
    Color opFill(Color c) => c.withValues(alpha: (c.a * fillScale).clamp(0.0, 1.0));
    // Brightness lifts the solid backdrop toward a lighter tone, makes cards a
    // little more opaque, and (on dark/glass) pulls secondary text toward ink.
    final lift = brightness.clamp(0.0, 1.0);
    Color up(Color c) => c.withValues(alpha: (c.a + lift * 0.08).clamp(0.0, 1.0));
    Color inkUp(Color c) => isLight ? c : Color.lerp(c, base.ink, lift * 0.5)!;
    final colors = KaalColors(
      bg: base.bg,
      appBg: Color.lerp(base.appBg, isLight ? const Color(0xFFFFFFFF) : const Color(0xFF34343C), lift)!,
      // surf2 is the fill most cards/rows actually use, so it must follow the
      // slider too — otherwise "Glass opacity" has almost no visible effect.
      // It scales alpha only (0×…4×) instead of blending to `solid`, because
      // surf2 also fills inputs that sit on surf cards — blending both to the
      // same solid colour would make those inputs vanish on the light theme.
      surf: up(op(base.surf)), surf2: up(opFill(base.surf2)), surf3: up(op(base.surf3)), bdr0: base.bdr0,
      ink: base.ink,
      ink2: inkUp(contrastText ? base.ink : base.ink2),
      ink3: inkUp(contrastText ? base.ink2 : base.ink3),
      ink4: inkUp(contrastText ? base.ink2 : base.ink4),
      bdr: base.bdr, bdr2: base.bdr2,
      successFg:  plainText ? base.ink  : base.successFg,
      labelMuted: contrastText ? base.ink2 : plainText ? base.ink3 : base.labelMuted,
      accent:   plainText ? base.ink  : accent,
      accent2:  plainText ? base.ink2 : KaalColors.legible(accent2, lightTheme: isLight),
      accentBg: plainText ? Colors.transparent : accentBg,
      plainText: plainText,
    );
    return KaalThemeData(
      colors: colors,
      type:   KaalType(fontFamily: fontFamily, numberFontFamily: numberFontFamily),
      shape:  const KaalShape(),
      motion: const KaalMotion(),
      mode:   mode,
      fontFamily:    fontFamily,
      fontSizeScale: fontSizeScale,
      glassBlur:     glassBlur,
      wallpaperFrost: glassOpacity,
    );
  }
}

class KaalTheme extends InheritedWidget {
  final KaalThemeData data;

  const KaalTheme({
    super.key,
    required this.data,
    required super.child,
  });

  static KaalThemeData of(BuildContext context) {
    final widget = context.dependOnInheritedWidgetOfExactType<KaalTheme>();
    assert(widget != null, 'No KaalTheme found in widget tree');
    return widget!.data;
  }

  @override
  bool updateShouldNotify(KaalTheme oldWidget) =>
      data.mode              != oldWidget.data.mode ||
      data.colors.accent     != oldWidget.data.colors.accent ||
      data.fontFamily        != oldWidget.data.fontFamily ||
      data.type.numberFontFamily != oldWidget.data.type.numberFontFamily ||
      data.fontSizeScale     != oldWidget.data.fontSizeScale ||
      data.glassBlur         != oldWidget.data.glassBlur ||
      data.wallpaperFrost    != oldWidget.data.wallpaperFrost ||
      data.colors.surf       != oldWidget.data.colors.surf ||
      data.colors.ink3       != oldWidget.data.colors.ink3 ||
      data.colors.plainText  != oldWidget.data.colors.plainText;
}
