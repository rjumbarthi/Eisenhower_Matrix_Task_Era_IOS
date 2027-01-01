import 'dart:ui';

import 'package:flutter/material.dart';

import '../../widgets/wallpaper_background.dart';

/// The liquid glass card the intro slides and onboarding are shown on: clear
/// body, light caught on one corner and [color] pooling in the other.
class SlideCard extends StatelessWidget {
  final Color color;
  final Widget child;
  const SlideCard({super.key, required this.color, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(child: WallpaperBackground()),
        Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Center(
              child: FractionallySizedBox(
                widthFactor: 0.88,
                heightFactor: 0.87,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 280),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          stops: const [0, 0.35, 0.7, 1],
                          colors: [
                            Colors.white.withAlpha(0x26),
                            Colors.white.withAlpha(0x05),
                            color.withAlpha(0x08),
                            color.withAlpha(0x2E),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: color.withAlpha(0x55), width: 1),
                      ),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
