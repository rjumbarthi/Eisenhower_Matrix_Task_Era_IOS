import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

/// Reports a deliberate horizontal swipe: 1 when the finger moves left (next),
/// -1 when it moves right (previous). Horizontal lists and sliders inside keep
/// their own drags.
class SwipeNav extends StatefulWidget {
  const SwipeNav({super.key, required this.onSwipe, required this.child, this.edges = true});

  /// Whether this one asks Android for the screen edges; off inside another.
  final bool edges;

  /// [fromEdge]: started at the left edge of the screen.
  final void Function(int direction, bool fromEdge) onSwipe;
  final Widget child;

  @override
  State<SwipeNav> createState() => _SwipeNavState();
}

class _SwipeNavState extends State<SwipeNav> {
  static const _gestures = MethodChannel('taskera/gestures');
  double _start = 0, _dx = 0;
  bool _excluding = false;

  // Android takes a swipe from either edge as Back. While this screen is on top,
  // ask it to leave a band of both edges to us (it allows 200dp a side).
  void _exclude(bool on) {
    if (defaultTargetPlatform != TargetPlatform.android || on == _excluding) return;
    _excluding = on;
    _gestures.invokeMethod<void>('excludeEdges', on).catchError((_) {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.edges) _exclude(ModalRoute.of(context)?.isCurrent ?? true);
  }

  @override
  void dispose() {
    _exclude(false);
    super.dispose();
  }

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
        // Blank space swipes too, not only what is drawn.
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (d) {
          _start = d.globalPosition.dx;
          _dx = 0;
        },
        onHorizontalDragUpdate: (d) => _dx += d.delta.dx,
        onHorizontalDragEnd: _end,
        child: widget.child,
      );
}

/// Swipes between a sub-screen's own tabs. Back past the first tab works as the
/// back button; forward stops at the last.
class TabSwipe extends StatelessWidget {
  const TabSwipe({super.key, required this.index, required this.count, required this.onIndex, required this.child});

  final int index, count;
  final ValueChanged<int> onIndex;
  final Widget child;

  @override
  Widget build(BuildContext context) => SwipeNav(
        edges: false,
        onSwipe: (dir, _) {
          final i = index + dir;
          if (i < 0) {
            Navigator.of(context).maybePop();
          } else if (i < count) {
            onIndex(i);
          }
        },
        child: child,
      );
}
