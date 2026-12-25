import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers/tasks_provider.dart';
import '../../data/providers/time_tracker_provider.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/quad_names.dart';
import '../../l10n/app_l10n.dart';
import '../../widgets/add_back_button.dart';
import '../../l10n/now.dart';

// ── Screen ────────────────────────────────────────────────────────────────────

class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors  = KaalTheme.of(context).colors;
    final done    = ref.watch(doneTasksProvider).valueOrNull ?? [];
    final tracker = ref.watch(timeTrackerProvider);

    // Stat calculations
    final completedCount = done.length;
    final overdueCount   = done.where((t) => t.isOverdue).length;
    final onTimeFrac     = completedCount > 0 ? 1.0 - (overdueCount / completedCount) : 0.0;
    final onTimePct      = (onTimeFrac * 100).round();
    final timeLogged     = tracker.elapsedSeconds;

    // Daily completions — last 7 days
    final now = DateTime.now();
    final dailyCounts = List.generate(7, (i) {
      final day = now.subtract(Duration(days: 6 - i));
      return done.where((t) {
        if (t.doneAt == null) return false;
        final d = t.doneAt!;
        return d.year == day.year && d.month == day.month && d.day == day.day;
      }).length;
    });

    // Per-quadrant done counts
    final qCounts  = [1, 2, 3, 4].map((q) => done.where((t) => t.quadrant == q).length).toList();
    final maxQuad  = qCounts.reduce((a, b) => a > b ? a : b);
    final quadFrac = qCounts.map((c) => maxQuad > 0 ? c / maxQuad : 0.0).toList();

    // AI insight — derived from real completion data
    final insight = _buildInsight(done, completedCount, qCounts);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Sub-bar
          Row(
            children: [
              AddBackButton(onTap: () => context.pop()),
              SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(AppL10n.of(context).taskAnalytics, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontVariations: [FontVariation('wght', 600)], fontSize: 19, letterSpacing: -0.5, color: colors.ink, height: 1.1)),
                    Text(AppL10n.of(context).last7Days, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink3, height: 1.2)),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 12),

          // Stat cells
          Row(
            children: [
              _StatCell(value: '$completedCount', label: trNow("Completed"),    colors: colors),
              SizedBox(width: 8),
              _StatCell(value: '$onTimePct%',     label: trNow("On-time rate"), colors: colors),
              SizedBox(width: 8),
              _StatCell(value: _fmtTime(timeLogged), label: trNow("Time logged"), colors: colors),
            ],
          ),
          SizedBox(height: 16),

          // Daily completions chart
          _SectionLabel(label: trNow("DAILY COMPLETIONS"), colors: colors),
          SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(width: 0.5, color: colors.bdr),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 80,
                  child: CustomPaint(
                    painter: _BarChartPainter(
                      values: dailyCounts,
                      color: KaalColors.acc,
                      bgColor: Colors.white.withAlpha(0x15),
                    ),
                    size: Size.infinite,
                  ),
                ),
                SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: ['M', 'T', 'W', 'T', 'F', 'S', 'S'].map(
                    (d) => SizedBox(width: 28, child: Center(child: Text(d, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, color: colors.ink3)))),
                  ).toList(),
                ),
              ],
            ),
          ),
          SizedBox(height: 16),

          // By quadrant
          _SectionLabel(label: trNow("BY QUADRANT"), colors: colors),
          SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(width: 0.5, color: colors.bdr),
            ),
            child: Column(
              children: [
                _QuadBar(label: context.quadLabel(1), value: quadFrac[0], count: qCounts[0], color: KaalColors.q1, colors: colors),
                SizedBox(height: 8),
                _QuadBar(label: context.quadLabel(2), value: quadFrac[1], count: qCounts[1], color: KaalColors.q2, colors: colors),
                SizedBox(height: 8),
                _QuadBar(label: context.quadLabel(3), value: quadFrac[2], count: qCounts[2], color: KaalColors.q3, colors: colors),
                SizedBox(height: 8),
                _QuadBar(label: context.quadLabel(4), value: quadFrac[3], count: qCounts[3], color: KaalColors.q4, colors: colors),
              ],
            ),
          ),
          SizedBox(height: 16),

          // On-time vs Overdue
          _SectionLabel(label: trNow("ON-TIME VS OVERDUE"), colors: colors),
          SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(width: 0.5, color: colors.bdr),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 100, height: 100,
                  child: CustomPaint(
                    painter: _DonutPainter(
                      fraction: onTimeFrac,
                      fgColor: colors.successFg,
                      bgColor: const Color(0xFFFF6B6B),
                      fontFamily: KaalTheme.of(context).fontFamily,
                    ),
                  ),
                ),
                SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _LegendRow(color: const Color(0xFF9FCD44), label: trNow("On-time"), value: '$onTimePct%', colors: colors),
                      SizedBox(height: 8),
                      _LegendRow(color: const Color(0xFFFF6B6B), label: trNow("Overdue"), value: '${100 - onTimePct}%', colors: colors),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 16),

          // AI Insight
          Container(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            decoration: BoxDecoration(
              color: const Color(0x120A84FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(width: 0.5, color: const Color(0x400A84FF)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(trNow("KAAL AI · INSIGHT"), style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: colors.textOrPlain(KaalColors.acc2))),
                SizedBox(height: 5),
                Text(
                  insight,
                  style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.textOrPlain(KaalColors.acc2), height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

String _fmtTime(int seconds) {
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  if (h > 0) return '${h}h ${m}m';
  if (m > 0) return '${m}m';
  return '0m';
}

// Derives the "Kaal AI" insight from real completed-task data: the weekday with
// the most completions and the most-completed quadrant. Falls back to a neutral
// prompt until there's enough history.
String _buildInsight(List<dynamic> done, int completedCount, List<int> qCounts) {
  if (completedCount < 3) {
    return trNow("Complete a few more tasks to unlock personalised insights.");
  }
  const weekdayNames = [
    'Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays', 'Fridays', 'Saturdays', 'Sundays',
  ];
  final wdCounts = List.filled(7, 0);
  for (final t in done) {
    final d = t.doneAt as DateTime?;
    if (d != null) wdCounts[d.weekday - 1]++;
  }
  var bestWd = 0;
  for (var i = 1; i < 7; i++) {
    if (wdCounts[i] > wdCounts[bestWd]) bestWd = i;
  }
  const qNames = ['Q1', 'Q2', 'Q3', 'Q4'];
  var bestQ = 0;
  for (var i = 1; i < 4; i++) {
    if (qCounts[i] > qCounts[bestQ]) bestQ = i;
  }
  return 'You complete the most tasks on ${weekdayNames[bestWd]}. '
      '${qNames[bestQ]} is your most-completed quadrant — schedule your deep work when you\'re most consistent.';
}

// ── Reusable widgets ──────────────────────────────────────────────────────────

class _StatCell extends StatelessWidget {
  final String value, label;
  final KaalColors colors;
  const _StatCell({required this.value, required this.label, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(width: 0.5, color: colors.bdr),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: TextStyle(fontFamily: KaalTheme.of(context).type.numberFontFamily, fontSize: 22, fontWeight: FontWeight.w700, color: colors.ink, height: 1.1)),
            Text(label, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, color: colors.ink3)),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;
  final KaalColors colors;
  const _SectionLabel({required this.label, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Text(label, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: colors.ink3));
  }
}

class _QuadBar extends StatelessWidget {
  final String label;
  final double value;
  final int count;
  final Color color;
  final KaalColors colors;
  const _QuadBar({required this.label, required this.value, required this.count, required this.color, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 90,
          child: Text(label, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 11, color: colors.ink2), overflow: TextOverflow.ellipsis),
        ),
        SizedBox(width: 8),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: SizedBox(
              height: 5,
              child: Row(
                children: [
                  Expanded(flex: (value * 100).round(), child: Container(color: color)),
                  Expanded(flex: (100 - (value * 100).round()).clamp(0, 100), child: Container(color: colors.surf3)),
                ],
              ),
            ),
          ),
        ),
        SizedBox(width: 8),
        Text(trfNow("{count} done", {'count': count}), style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 9, color: colors.ink3)),
      ],
    );
  }
}

class _LegendRow extends StatelessWidget {
  final Color color;
  final String label, value;
  final KaalColors colors;
  const _LegendRow({required this.color, required this.label, required this.value, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        SizedBox(width: 8),
        Expanded(child: Text(label, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, color: colors.ink))),
        Text(value, style: TextStyle(fontFamily: KaalTheme.of(context).fontFamily, fontSize: 13, fontWeight: FontWeight.w700, color: colors.textOrPlain(color))),
      ],
    );
  }
}

// ── CustomPainters ────────────────────────────────────────────────────────────

class _BarChartPainter extends CustomPainter {
  final List<int> values;
  final Color color, bgColor;
  const _BarChartPainter({required this.values, required this.color, required this.bgColor});

  @override
  void paint(Canvas canvas, Size size) {
    final max = values.reduce((a, b) => a > b ? a : b).toDouble();
    final barW = size.width / (values.length * 2 - 1);
    final gap = barW;

    for (int i = 0; i < values.length; i++) {
      final x = i * (barW + gap);
      final barH = max > 0 ? (values[i] / max) * size.height : 0.0; // all-zero week → empty bars, not NaN
      final bgRect = RRect.fromRectAndRadius(Rect.fromLTWH(x, 0, barW, size.height), const Radius.circular(3));
      final barRect = RRect.fromRectAndRadius(Rect.fromLTWH(x, size.height - barH, barW, barH), const Radius.circular(3));
      canvas.drawRRect(bgRect, Paint()..color = bgColor);
      canvas.drawRRect(barRect, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_BarChartPainter old) => false;
}

class _DonutPainter extends CustomPainter {
  final double fraction;
  final Color fgColor, bgColor;
  final String fontFamily;
  const _DonutPainter({required this.fraction, required this.fgColor, required this.bgColor, required this.fontFamily});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;
    final strokeW = 14.0;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round;

    // Background arc
    paint.color = bgColor;
    canvas.drawCircle(center, radius, paint);

    // Foreground arc
    paint.color = fgColor;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -1.5708, // start at top (-π/2)
      fraction * 6.2832,
      false,
      paint,
    );

    // Center text
    final tp = TextPainter(
      text: TextSpan(
        text: '${(fraction * 100).round()}%',
        style: TextStyle(fontFamily: fontFamily, fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_DonutPainter old) => false;
}
