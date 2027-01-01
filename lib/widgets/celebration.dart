import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/kaal_colors.dart';

/// Full-screen "all set": a check mark pops in while confetti falls, then
/// [onDone] is called.
class Celebration extends StatefulWidget {
  final VoidCallback onDone;
  const Celebration({super.key, required this.onDone});

  @override
  State<Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<Celebration> with SingleTickerProviderStateMixin {
  late final _run = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900))
    ..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Taps do nothing while it plays.
    return AbsorbPointer(
      child: ColoredBox(
        color: const Color(0x99000000),
        child: CustomPaint(
          foregroundPainter: _Confetti(_run),
          child: Center(
            child: ScaleTransition(
              scale: CurvedAnimation(parent: _run, curve: const Interval(0, 0.4, curve: Curves.elasticOut)),
              child: Container(
                width: 112, height: 112,
                decoration: const BoxDecoration(color: KaalColors.q2, shape: BoxShape.circle),
                child: const Icon(Icons.check_rounded, size: 72, color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Confetti extends CustomPainter {
  final Animation<double> t;
  _Confetti(this.t) : super(repaint: t);

  static const _colors = [KaalColors.q1, KaalColors.q2, KaalColors.q3, KaalColors.acc, Color(0xFFFFB900)];

  @override
  void paint(Canvas canvas, Size size) {
    // Same seed every frame, so each piece keeps its own path.
    final r = math.Random(7);
    final paint = Paint();
    for (var i = 0; i < 120; i++) {
      // Burst from the middle, then fall.
      final angle = r.nextDouble() * 2 * math.pi;
      final reach = (0.25 + r.nextDouble() * 0.75) * size.width * 0.75;
      final out = Curves.easeOutCubic.transform(t.value);
      final x = size.width / 2 + math.cos(angle) * reach * out;
      final y = size.height / 2 + math.sin(angle) * reach * out + size.height * 0.35 * t.value * t.value;
      paint.color = _colors[i % _colors.length].withValues(alpha: 1 - math.max(0, t.value - 0.75) * 4);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle + t.value * 8 * (r.nextBool() ? 1 : -1));
      canvas.drawRect(const Rect.fromLTWH(-4, -2.5, 8, 5), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => false;
}
