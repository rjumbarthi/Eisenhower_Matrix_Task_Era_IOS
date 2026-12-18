import 'package:flutter/material.dart';

// Shared fixed-size tap area for top-bar action icons on every main screen.
class TopIcoButton extends StatelessWidget {
  static const double size = 40;

  final Widget icon;
  final VoidCallback? onTap;

  const TopIcoButton({super.key, required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: size,
        height: size,
        child: Center(child: icon),
      ),
    );
  }
}
