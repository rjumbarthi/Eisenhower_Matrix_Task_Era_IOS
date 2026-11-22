import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import '../theme/kaal_theme.dart';
import '../theme/kaal_shape.dart';

/// Frosted-glass backdrop: blurs the wallpaper behind [child] when the
/// "Frosted glass" setting is on; a no-op otherwise.
class Frosted extends StatelessWidget {
  final Widget child;
  final BorderRadiusGeometry borderRadius;
  const Frosted({super.key, required this.child, required this.borderRadius});

  @override
  Widget build(BuildContext context) {
    if (!KaalTheme.of(context).glassBlur) return child;
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: child,
      ),
    );
  }
}

class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadiusGeometry? borderRadius;

  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    final radius = borderRadius ?? KaalShape.card;
    return Frosted(
      borderRadius: radius,
      child: Container(
        decoration: BoxDecoration(
          color: colors.surf,
          borderRadius: radius,
          border: Border.all(width: 0.5, color: colors.bdr),
        ),
        padding: padding ?? const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: child,
      ),
    );
  }
}
