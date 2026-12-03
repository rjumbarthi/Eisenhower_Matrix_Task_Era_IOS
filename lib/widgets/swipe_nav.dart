import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

/// Reports a deliberate horizontal swipe: 1 when the finger moves left (next),
/// -1 when it moves right (previous). Horizontal lists and sliders inside keep
/// their own drags.
class SwipeNav extends StatefulWidget {
  const SwipeNav({super.key, required this.onSwipe, required this.child});

  /// [fromEdge]: started at the left edge of the screen.
  final void Function(int direction, bool fromEdge) onSwipe;
  final Widget child;

  @override
  State<SwipeNav> createState() => _SwipeNavState();
}

class _SwipeNavState extends State<SwipeNav> {
  double _start = 0, _dx = 0;

  void _end(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final far = _dx.abs() > MediaQuery.sizeOf(context).width * 0.35;
    final fast = _dx.abs() > 60 && v.abs() > 300 && v.sign == _dx.sign;
    if (far || fast) widget.onSwipe(_dx < 0 ? 1 : -1, _start < 32);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        // Not the mouse: dragging there selects text.
        supportedDevices: const {
          PointerDeviceKind.touch, PointerDeviceKind.stylus, PointerDeviceKind.trackpad,
        },
        excludeFromSemantics: true,
        onHorizontalDragStart: (d) {
          _start = d.globalPosition.dx;
          _dx = 0;
        },
        onHorizontalDragUpdate: (d) => _dx += d.delta.dx,
        onHorizontalDragEnd: _end,
        child: widget.child,
      );
}
