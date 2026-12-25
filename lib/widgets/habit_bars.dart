import 'package:flutter/material.dart';

import '../data/habit_math.dart';
import '../l10n/now.dart';

/// A bar per day of a habit. Starts with 7 and narrows to 23 a row, then fills
/// up to three rows; after that the oldest days drop off.
class HabitBars extends StatelessWidget {
  const HabitBars({super.key, required this.bars, required this.color, this.height = 5});

  final List<int> bars; // from [habitBars]
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final slots = bars.length.clamp(7, habitBarsPerRow);
    final rows = bars.isEmpty ? 1 : (bars.length / slots).ceil();
    final gap = slots > 12 ? 1.5 : 2.0;
    final done = bars.where((b) => b == 1).length;
    return Semantics(
      label: trfNow("{done} of {length} days done", {'done': done, 'length': bars.length}),
      child: Column(children: [
        for (var r = 0; r < rows; r++) ...[
          if (r > 0) const SizedBox(height: 2),
          Row(children: [
            for (var i = 0; i < slots; i++) ...[
              if (i > 0) SizedBox(width: gap),
              Expanded(
                child: Container(
                  height: height,
                  decoration: BoxDecoration(
                    color: color.withAlpha(switch (bars.elementAtOrNull(r * slots + i)) {
                      1 => 0xE5,
                      2 => 0x66,
                      _ => 0x1F,
                    }),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ]),
        ],
      ]),
    );
  }
}
