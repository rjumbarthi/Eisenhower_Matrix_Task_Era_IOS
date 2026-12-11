import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/xp_provider.dart';
import '../../l10n/app_l10n.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/coins_upsell.dart';
import '../../widgets/kaal_avatar.dart';
import '../../widgets/kaal_sub_header.dart';
import '../../widgets/progress_ring.dart';
import '../../widgets/skill_row.dart';
import '../../widgets/tinted_card.dart';

/// Level frames in unlock order (see [avatarFrameForLevel]).
const _kFrameLevels = [5, 10, 20, 30];

/// Your progress: level + XP, life skills, avatar frames. Reached from the Level strip on Focus and Profile's card.
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(progressionProvider);
    if (!ref.watch(coinsVisibleProvider)) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        KaalSubHeader(title: context.tr('Your progress'), subtitle: ''),
        const Padding(padding: EdgeInsets.all(12), child: CoinsUpsell()),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KaalSubHeader(
          title: context.tr('Your progress'),
          subtitle: context.trf('Level {n}', {'n': p.level}),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
            children: [
              _LevelHero(p: p),
              const SizedBox(height: 12),
              CardSection(title: context.tr('SKILLS'), children: [
                for (final s in kSkills)
                  SkillRow(skill: s, xp: p.skills[s] ?? 0, colors: KaalTheme.of(context).colors),
              ]),
              const SizedBox(height: 12),
              _Frames(level: p.level),
            ],
          ),
        ),
      ],
    );
  }
}

class _LevelHero extends StatelessWidget {
  final Progression p;
  const _LevelHero({required this.p});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return TintedCard(
      color: KaalColors.acc,
      child: Row(children: [
        ProgressRing(
          value: p.levelPct,
          size: 64,
          strokeWidth: 5,
          color: KaalColors.acc,
          center: Text('${p.level}', style: t.type.number.copyWith(fontSize: 22, color: t.colors.ink)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.trf('{n} coins earned', {'n': p.lifetime}),
                style: t.type.section.copyWith(color: t.colors.ink)),
            const SizedBox(height: 2),
            Text(context.trf('{n} coins to level {l}', {'n': p.toNextLevel, 'l': p.level + 1}),
                style: t.type.label.copyWith(color: t.colors.ink3)),
            if (!p.synced) ...[
              const SizedBox(height: 6),
              Text(context.tr('Saved on this device. Sign in to sync and earn reward points.'),
                  style: t.type.label.copyWith(color: t.colors.ink3)),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _Frames extends StatelessWidget {
  final int level;
  const _Frames({required this.level});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return CardSection(
      title: context.tr('AVATAR FRAMES'),
      children: [
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          for (final lv in _kFrameLevels)
            Opacity(
              opacity: level >= lv ? 1 : 0.35,
              child: Column(children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(width: 2, color: kKaalAvatarColors[avatarFrameForLevel(lv)!]),
                  ),
                  child: const KaalAvatar(size: 36),
                ),
                const SizedBox(height: 4),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  if (level < lv) ...[
                    Icon(Icons.lock_outline_rounded, size: 11, color: t.colors.ink3),
                    const SizedBox(width: 2),
                  ],
                  Text(context.trf('Lv {n}', {'n': lv}),
                      style: t.type.label.copyWith(color: t.colors.ink2)),
                ]),
              ]),
            ),
        ]),
      ],
    );
  }
}
