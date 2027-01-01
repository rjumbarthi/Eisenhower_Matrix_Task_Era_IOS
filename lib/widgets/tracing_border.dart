import 'package:flutter/material.dart';

/// Rounded border that draws itself once on mount — starting at the top-left
/// corner and running clockwise around the card until it meets its start.
class TracingBorder extends StatefulWidget {
  final Widget child;
  final Color color;
  /// Several colours running round the border, in place of [color].
  final List<Color>? colors;
  /// The border draws itself again when this changes.
  final Object? replay;
  final double radius;
  final double width;
  final Duration duration;

  const TracingBorder({
    super.key,
    required this.child,
    this.color = Colors.white,
    this.colors,
    this.replay,
    this.radius = 14,
    this.width = 1,
    this.duration = const Duration(milliseconds: 1400),
  });

  @override
  State<TracingBorder> createState() => _TracingBorderState();
}

class _TracingBorderState extends State<TracingBorder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: widget.duration);

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _c.value = 1;
  }

  @override
  void didUpdateWidget(TracingBorder old) {
    super.didUpdateWidget(old);
    if (old.replay != widget.replay && !MediaQuery.disableAnimationsOf(context)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _TracePainter(
        progress: CurvedAnimation(parent: _c, curve: Curves.easeInOutCubic),
        color: widget.color,
        colors: widget.colors,
        radius: widget.radius,
        width: widget.width,
      ),
      child: widget.child,
    );
  }
}

class _TracePainter extends CustomPainter {
  final Animation<double> progress;
  final Color color;
  final List<Color>? colors;
  final double radius;
  final double width;

  _TracePainter({
    required this.progress,
    required this.color,
    this.colors,
    required this.radius,
    required this.width,
  }) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0) return;
    final rect = (Offset.zero & size).deflate(width / 2);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color;
    if (colors != null) {
      paint.shader = SweepGradient(colors: [...colors!, colors!.first]).createShader(rect);
    }
    if (t >= 1) {
      canvas.drawPath(path, paint);
      return;
    }
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * t), paint);
    }
  }

  @override
  bool shouldRepaint(_TracePainter old) =>
      old.color != color || old.colors != colors || old.radius != radius || old.width != width;
}
