import 'package:flutter/material.dart';

/// Wraps any widget with a scale-press animation (97% on press, 100% on release).
/// Use for buttons, icon buttons, and any tappable element that needs tactile feedback.
/// Long-press menus are per-screen bottom sheets on KaalSheetSurface (theme-aware).
class KaalPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scaleDown;
  final bool enabled;

  const KaalPressable({
    super.key,
    required this.child,
    this.onTap,
    this.scaleDown = 0.97,
    this.enabled = true,
  });

  @override
  State<KaalPressable> createState() => _KaalPressableState();
}

class _KaalPressableState extends State<KaalPressable> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(button: true, child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown:   widget.enabled ? (_) => _setPressed(true)  : null,
      onTapUp:     widget.enabled ? (_) => _setPressed(false) : null,
      onTapCancel: widget.enabled ? ()  => _setPressed(false) : null,
      onTap:       widget.enabled ? widget.onTap : null,
      child: AnimatedScale(
        scale: _pressed ? widget.scaleDown : 1.0,
        duration: _pressed
            ? const Duration(milliseconds: 80)
            : const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    ));
  }

  void _setPressed(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }
}
