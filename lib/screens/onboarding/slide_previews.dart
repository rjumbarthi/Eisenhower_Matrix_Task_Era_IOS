import 'package:flutter/material.dart';

import '../../l10n/app_l10n.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../l10n/now.dart';

/// Static mini-mockups for the intro slides, index-matched to `_slides` in
/// intro_slides_screen.dart. Pure widgets, no data or providers.
/// Only the outer card is tinted; everything inside is transparent.
Widget slidePreview(BuildContext context, int index, Color color) {
  final t = KaalTheme.of(context);
  final p = _P(t.colors, t.fontFamily, color, context);
  final body = switch (index) {
    0 => p.matrix(),
    1 => p.doNow(),
    2 => p.habits(),
    3 => p.coins(),
    4 => p.calendar(),
    5 => p.notes(),
    6 => p.goals(),
    7 => p.analytics(),
    _ => p.history(),
  };
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      border: Border.all(width: 1.2, color: color.withAlpha(0x70)),
    ),
    child: body,
  );
}

class _P {
  final KaalColors c;
  final String font;
  final Color color;
  final BuildContext cx;
  _P(this.c, this.font, this.color, this.cx);

  String tr(String s) => cx.tr(s);

  TextStyle ts(double size, {Color? col, int w = 500}) => TextStyle(
      fontFamily: font, fontSize: size, height: 1.2, color: col ?? c.ink,
      fontVariations: [FontVariation('wght', w.toDouble())]);

  Widget chip(String label, Color col) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(width: 0.5, color: col.withAlpha(0x66)),
        ),
        child: Text(trNow(label), style: ts(11, col: col, w: 600)),
      );

  Widget circle(bool done, Color col) => Container(
        width: 20, height: 20,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done ? col.withAlpha(0x26) : null,
          border: Border.all(width: 1.5, color: col),
        ),
        child: done ? Icon(Icons.check_rounded, size: 13, color: col) : null,
      );

  // ── Tasks: the four quadrants ────────────────────────────────────────────
  Widget matrix() {
    Widget q(String label, String task, Color col) => Expanded(
          child: Container(
            height: 78,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: col.withAlpha(0x26),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(width: 1, color: col.withAlpha(0x80)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr(task), maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(12)),
              const Spacer(),
              Text(tr(label).toUpperCase(), style: ts(10, col: col, w: 700)),
            ]),
          ),
        );
    return Column(children: [
      Row(children: [
        q('Do', 'Send the proposal', KaalColors.q1), const SizedBox(width: 8),
        q('Schedule', 'Plan the quarter', KaalColors.q2),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        q('Delegate', 'Book the flights', KaalColors.q3), const SizedBox(width: 8),
        q('Eliminate', 'Sort old emails', KaalColors.q4),
      ]),
    ]);
  }

  // ── Do This Task Now ─────────────────────────────────────────────────────
  Widget doNow() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.bolt_rounded, size: 16, color: KaalColors.q1),
          const SizedBox(width: 6),
          Text(tr('DO THIS TASK NOW'), style: ts(11, col: KaalColors.q1, w: 700)),
        ]),
        const SizedBox(height: 12),
        Text(tr('Send the proposal'), style: ts(20, w: 700)),
        const SizedBox(height: 8),
        Row(children: [
          chip(tr('Do'), KaalColors.q1), const SizedBox(width: 6),
          chip(tr('Due today'), c.ink2),
        ]),
        const SizedBox(height: 14),
        Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(color: KaalColors.q1, borderRadius: BorderRadius.circular(10)),
          child: Text(tr('Start focus'), style: ts(14, col: Colors.white, w: 700)),
        ),
      ]);

  // ── Habits ───────────────────────────────────────────────────────────────
  Widget habits() {
    Widget row(String name, String streak, bool done, Color col) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            circle(done, col), const SizedBox(width: 12),
            Expanded(child: Text(tr(name), style: ts(14))),
            chip('🔥 $streak', KaalColors.q3),
          ]),
        );
    return Column(children: [
      row('Morning walk', '12', true, KaalColors.q2),
      row('Read 20 pages', '5', true, KaalColors.acc2),
      row('Stretch', '3', false, KaalColors.q3),
    ]);
  }

  // ── Coins & rewards ──────────────────────────────────────────────────────
  Widget coins() {
    const gold = Color(0xFFFFC53D);
    Widget good(String brand, String sub, IconData icon) => Expanded(
          child: Container(
            height: 70,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(width: 0.5, color: color.withAlpha(0x33)),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 22, color: color.withAlpha(0xCC)),
              const SizedBox(height: 4),
              Text(brand, style: ts(9, col: c.ink, w: 700), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(trNow(sub),   style: ts(8,  col: c.ink3),       textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        circle(true, color), const SizedBox(width: 10),
        Expanded(child: Text(tr('Finish a task or habit'), style: ts(14))),
        chip('+5 ${tr('Coins')}', gold),
      ]),
      const SizedBox(height: 14),
      Row(children: [
        good('Lululemon', 'Yoga mat',    Icons.self_improvement_rounded),
        good('Nike',      'Air Max',     Icons.directions_run_rounded),
        good('Yeti',      'Bottle',      Icons.local_drink_rounded),
        good('Apple',     'Watch',       Icons.watch_rounded),
      ]),
      const SizedBox(height: 8),
      Text(tr('Examples of goods you can redeem'), style: ts(11, col: c.ink3)),
    ]);
  }

  // ── Calendar ─────────────────────────────────────────────────────────────
  Widget calendar() {
    Widget slot(String time, String title, Color col, {double h = 40}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 46, child: Text(time, style: ts(11, col: c.ink3))),
            Expanded(
              child: Container(
                height: h,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: col.withAlpha(0x1F),
                  borderRadius: BorderRadius.circular(8),
                  border: Border(left: BorderSide(width: 3, color: col)),
                ),
                child: Text(tr(title), style: ts(13)),
              ),
            ),
          ]),
        );
    return Column(children: [
      slot('9:00', 'Deep work', KaalColors.q1, h: 52),
      slot('11:00', 'Team sync', KaalColors.q3),
      slot('13:00', 'Plan the quarter', KaalColors.q2),
    ]);
  }

  // ── Notes ────────────────────────────────────────────────────────────────
  Widget notes() {
    Widget line(String s, bool done, Color col) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            circle(done, col), const SizedBox(width: 10),
            // Wraps: translations run longer than the English.
            Flexible(
              child: Text(tr(s), style: ts(13, col: done ? c.ink3 : c.ink)
                  .copyWith(decoration: done ? TextDecoration.lineThrough : null)),
            ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('Launch ideas'), style: ts(17, w: 700)),
      line('Write the announcement', true, KaalColors.q1),
      line('Ask for feedback', false, KaalColors.q2),
      line('Turn this note into a task', false, KaalColors.q3),
    ]);
  }

  // ── Goals ────────────────────────────────────────────────────────────────
  Widget goals() {
    Widget goal(String name, double v, Color col) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(tr(name), style: ts(14))),
              Text('${(v * 100).round()}%', style: ts(12, col: col, w: 700)),
            ]),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(value: v, minHeight: 6,
                  color: col, backgroundColor: col.withAlpha(0x26)),
            ),
          ]),
        );
    return Column(children: [
      goal('Run a 10K', 0.6, KaalColors.q2),
      goal('Launch the app', 0.35, KaalColors.q1),
    ]);
  }

  // ── Analytics ────────────────────────────────────────────────────────────
  Widget analytics() {
    const v = [0.4, 0.7, 0.5, 0.9, 0.6, 0.3, 0.55];
    return SizedBox(
      height: 110,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final (i, h) in v.indexed)
          Expanded(
            child: Container(
              height: 110 * h,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                  color: [KaalColors.q1, KaalColors.q2, KaalColors.q3, KaalColors.q4][i % 4],
                  borderRadius: BorderRadius.circular(5)),
            ),
          ),
      ]),
    );
  }

  // ── History ──────────────────────────────────────────────────────────────
  Widget history() {
    Widget item(String s, Color col) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Icon(Icons.check_circle_rounded, size: 16, color: col),
            const SizedBox(width: 10),
            Text(tr(s), style: ts(13)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('TODAY'), style: ts(10, col: c.ink3, w: 700)),
      item('Send the proposal', KaalColors.q1), item('Morning walk', KaalColors.q2),
      const SizedBox(height: 6),
      Text(tr('YESTERDAY'), style: ts(10, col: c.ink3, w: 700)),
      item('Plan the quarter', KaalColors.q3),
    ]);
  }
}
