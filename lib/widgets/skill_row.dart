import 'package:flutter/material.dart';

import '../data/providers/xp_provider.dart';
import '../l10n/app_l10n.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';
import 'progress_bar.dart';

const kSkillNames = {
  'planning': 'Planning', 'execution': 'Execution', 'consistency': 'Consistency',
  'focus': 'Focus', 'achievement': 'Achievement',
};
const kSkillColors = {
  'planning': KaalColors.q2, 'execution': KaalColors.acc, 'consistency': KaalColors.q3,
  'focus': KaalColors.acc2, 'achievement': KaalColors.q4,
};

/// One life skill: name, level (same curve as the overall level), bar.
class SkillRow extends StatelessWidget {
  final String skill;
  final int xp;
  final KaalColors colors;
  const SkillRow({super.key, required this.skill, required this.xp, required this.colors});

  @override
  Widget build(BuildContext context) {
    final font = KaalTheme.of(context).fontFamily;
    final color = kSkillColors[skill]!;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(context.tr(kSkillNames[skill]!),
              style: TextStyle(fontFamily: font, fontSize: 11, color: colors.ink2, height: 1.3)),
          const Spacer(),
          Text(context.trf('Lv {n}', {'n': '${levelForXp(xp)}'}),
              style: TextStyle(fontFamily: font, fontSize: 11, fontWeight: FontWeight.w600,
                  color: colors.textOrPlain(color), height: 1.3)),
        ]),
        const SizedBox(height: 4),
        KaalProgressBar(value: levelProgress(xp), color: color),
      ]),
    );
  }
}

