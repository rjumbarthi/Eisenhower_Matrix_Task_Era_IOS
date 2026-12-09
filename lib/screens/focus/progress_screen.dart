import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers/feature_flags_provider.dart';
import '../../data/providers/habits_provider.dart';
import '../../data/providers/xp_provider.dart';
import '../../l10n/app_l10n.dart';
import '../../routing/routes.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/kaal_avatar.dart';
import '../../widgets/kaal_pill.dart';
import '../../widgets/kaal_sub_header.dart';
import '../../widgets/progress_bar.dart';
import '../../widgets/progress_ring.dart';
import '../../widgets/skill_row.dart';

/// Reward-point streak milestones (server rules, migration 012).
const kRpMilestones = [(7, 100), (30, 300), (90, 750)];

/// Level frames in unlock order (see [avatarFrameForLevel]).
const _kFrameLevels = [5, 10, 20, 30];

/// Your progress: level + XP, life skills, reward points, achievements,
/// avatar frames. Reached from the Level strip on Focus and Profile's card.
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(progressionProvider);
    final streak = maxStreakDays(ref.watch(habitsProvider).valueOrNull ?? const []);
    final rewardsOn = p.synced && ref.watch(featureEnabledProvider('rewards'));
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
              _Section(title: context.tr('SKILLS'), children: [
                for (final s in kSkills)
                  SkillRow(skill: s, xp: p.skills[s] ?? 0, colors: KaalTheme.of(context).colors),
              ]),
              const SizedBox(height: 12),
              _RewardPoints(p: p, streak: streak, rewardsOn: rewardsOn),
              const SizedBox(height: 12),
              _LinkRow(
                icon: Icons.emoji_events_outlined,
                label: context.tr('Achievements'),
                onTap: () => context.go(KaalRoutes.habitsAchievements),
              ),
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
    return _Card(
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
            Text(context.trf('{n} XP', {'n': p.totalXp}),
                style: t.type.section.copyWith(color: t.colors.ink)),
            const SizedBox(height: 2),
            Text(context.trf('{n} XP to level {l}', {'n': p.toNextLevel, 'l': p.level + 1}),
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

class _RewardPoints extends StatelessWidget {
  final Progression p;
  final int streak;
  final bool rewardsOn;
  const _RewardPoints({required this.p, required this.streak, required this.rewardsOn});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return _Section(
      title: context.tr('REWARD POINTS'),
      trailing: KaalPill(label: context.trf('{n} RP', {'n': p.rp}), color: KaalColors.q2),
      children: [
        for (final (days, rp) in kRpMilestones)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Text(context.trf('{n}-day habit streak', {'n': days}),
                    style: t.type.label.copyWith(color: t.colors.ink2)),
                const Spacer(),
                Text(streak >= days ? context.tr('Reached') : context.trf('{n} / {total} days', {'n': streak, 'total': days}),
                    style: t.type.label.copyWith(color: t.colors.ink3)),
                const SizedBox(width: 8),
                Text(context.trf('+{n} RP', {'n': rp}),
                    style: t.type.label.copyWith(color: t.colors.textOrPlain(KaalColors.q2))),
              ]),
              const SizedBox(height: 4),
              KaalProgressBar(value: (streak / days).clamp(0.0, 1.0), color: KaalColors.q2),
            ]),
          ),
        const SizedBox(height: 10),
        Text(context.tr('Streak days count when they sync the same day.'),
            style: t.type.label.copyWith(color: t.colors.ink3)),
        if (rewardsOn) ...[
          const SizedBox(height: 10),
          _LinkRow(
            icon: Icons.card_giftcard_outlined,
            label: context.tr('Rewards'),
            onTap: () => context.go(KaalRoutes.rewards),
            inCard: true,
          ),
        ],
      ],
    );
  }
}

class _Frames extends StatelessWidget {
  final int level;
  const _Frames({required this.level});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return _Section(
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

// ── Building blocks ───────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  final Widget child;
  final Color? color;
  const _Card({required this.child, this.color});

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: color?.withAlpha(0x0F) ?? Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(width: 0.5, color: color?.withAlpha(0x33) ?? colors.bdr),
      ),
      child: child,
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final List<Widget> children;
  const _Section({required this.title, this.trailing, required this.children});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return _Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(title, style: TextStyle(fontFamily: t.fontFamily, fontSize: 9, fontWeight: FontWeight.w700,
              letterSpacing: 0.5, color: t.colors.ink3, height: 1)),
          const Spacer(),
          ?trailing,
        ]),
        ...children,
      ]),
    );
  }
}

class _LinkRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool inCard;
  const _LinkRow({required this.icon, required this.label, required this.onTap, this.inCard = false});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    final row = Row(children: [
      Icon(icon, size: 16, color: t.colors.ink2),
      const SizedBox(width: 8),
      Expanded(child: Text(label, style: t.type.bodyMedium.copyWith(color: t.colors.ink))),
      Icon(Icons.chevron_right_rounded, size: 18, color: t.colors.ink3),
    ]);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: inCard ? row : _Card(child: row),
    );
  }
}
