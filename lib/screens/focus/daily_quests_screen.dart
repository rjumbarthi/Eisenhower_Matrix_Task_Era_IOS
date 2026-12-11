import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers/ai_access_provider.dart';
import '../../data/providers/quests_provider.dart';
import '../../data/providers/rewards_provider.dart';
import '../../domain/rewards/challenges.dart';
import '../../domain/quests/daily_quests.dart';
import '../../l10n/app_l10n.dart';
import '../../routing/routes.dart';
import '../../services/analytics_service.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/dual_pane.dart';
import '../../widgets/kaal_pill.dart';
import '../../widgets/kaal_pressable.dart';
import '../../widgets/kaal_sheet.dart';
import '../../widgets/kaal_sub_header.dart';
import '../../widgets/progress_bar.dart';
import '../../widgets/progress_ring.dart';
import '../../widgets/tinted_card.dart';

/// Wide-screen selection: the [QuestKind] shown in the right pane.
final questPaneProvider = StateProvider<QuestKind?>((ref) => null);

const _kQuadColor = {1: KaalColors.q1, 2: KaalColors.q2, 3: KaalColors.q3, 4: KaalColors.q4};

Color questColor(BuildContext context, Quest q) => switch (q.kind) {
      QuestKind.habit => q.habitColor != null ? Color(q.habitColor!) : KaalColors.q2,
      QuestKind.focus => KaalTheme.of(context).colors.accent,
      _ => _kQuadColor[q.quadrant] ?? KaalColors.q2,
    };

String questTitle(BuildContext context, QuestKind k) => context.tr(switch (k) {
      QuestKind.q2Task   => 'Finish your top Q2 task',
      QuestKind.habit    => 'Check in a habit',
      QuestKind.focus    => 'Focus for 25 minutes',
      QuestKind.goalTask => 'Move a goal forward',
    });

String questDescription(BuildContext context, Quest q) => q.kind == QuestKind.focus
    ? context.trf('{n} of {total} min so far',
        {'n': (q.progress * kFocusQuestMinutes).floor(), 'total': kFocusQuestMinutes})
    : q.subject;

class DailyQuestsScreen extends ConsumerWidget {
  const DailyQuestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = KaalTheme.of(context).colors;
    final async = ref.watch(dailyQuestsProvider);
    final quests = async.valueOrNull ?? const <Quest>[];
    final doneCount = quests.where((q) => q.done).length;
    final selected = ref.watch(questPaneProvider);
    final selectedQuest = quests.where((q) => q.kind == selected).firstOrNull;

    void open(Quest q) {
      AnalyticsService.instance.capture('quest_opened', props: {'kind': q.kind.name, 'done': q.done});
      if (DualPane.isActive(context)) {
        ref.read(questPaneProvider.notifier).state = q.kind;
      } else {
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          barrierColor: const Color(0xB3000000),
          builder: (_) => _QuestSheet(kind: q.kind),
        );
      }
    }

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KaalSubHeader(
          title: context.tr('Daily quests'),
          subtitle: quests.isEmpty
              ? ''
              : context.trf('{done} of {total} done', {'done': doneCount, 'total': quests.length}),
        ),
        Expanded(
          child: async.when(
            loading: () => const Center(child: _Loading()),
            error: (_, _) => _Message(text: context.tr("Couldn't load quests")),
            data: (qs) => qs.isEmpty
                ? _Message(text: context.tr('Add a task or habit to get quests'))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
                    children: [
                      _DailyProgress(done: doneCount, total: qs.length,
                          xp: qs.fold(0, (s, q) => s + q.xp)),
                      const SizedBox(height: 12),
                      const _ChallengesCard(),
                      for (final q in qs) ...[
                        _QuestCard(quest: q, onTap: () => open(q)),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );

    return DualPaneLayout(
      left: left,
      right: selectedQuest == null
          ? null
          : Padding(
              padding: const EdgeInsets.all(12),
              child: SingleChildScrollView(child: _QuestDetail(quest: selectedQuest)),
            ),
      emptyRight: (_) => DualPaneEmpty(label: context.tr('Select a quest'), color: colors.ink3),
    );
  }
}

// ── Daily progress ────────────────────────────────────────────────────────────

class _DailyProgress extends ConsumerWidget {
  final int done, total, xp;
  const _DailyProgress({required this.done, required this.total, required this.xp});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = KaalTheme.of(context);
    final pct = total == 0 ? 0.0 : done / total;
    return Row(
      children: [
        ProgressRing(
          value: pct, size: 48, strokeWidth: 4, color: t.colors.successFg,
          center: Text('$done/$total', style: t.type.body.copyWith(
              fontFamily: t.type.numberFontFamily, fontWeight: FontWeight.w700, color: t.colors.ink)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr("Today's quests").toUpperCase(),
                  style: TextStyle(fontFamily: t.fontFamily, fontSize: 11, fontWeight: FontWeight.w700,
                      letterSpacing: 0.4, color: t.colors.ink3, height: 1)),
              const SizedBox(height: 6),
              Text(
                  ref.watch(isProProvider)
                      ? context.trf('{n} coins available today', {'n': xp})
                      : context.tr('Small steps, done daily'),
                  style: t.type.bodyMedium.copyWith(color: t.colors.ink)),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Weekly challenges (signed in only: bonus XP is server-side) ───────────────

class _ChallengesCard extends ConsumerWidget {
  const _ChallengesCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final units = ref.watch(rpUnitsProvider).valueOrNull;
    if (units == null || !ref.watch(isProProvider)) return const SizedBox.shrink(); // challenge bonuses are Coins: Pro only
    final t = KaalTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: CardSection(
        title: context.tr('THIS WEEK'),
        trailing: GestureDetector(
          onTap: () => context.push(KaalRoutes.rewardRules),
          child: Text(context.tr('How rewards work'),
              style: t.type.label.copyWith(color: t.colors.ink3, decoration: TextDecoration.underline)),
        ),
        children: [
          for (final p in challengeProgress(units, DateTime.now())) ...[
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: Text(context.tr(p.challenge.title),
                  style: t.type.bodyMedium.copyWith(color: t.colors.ink))),
              Text('${p.count}/${p.challenge.tiers.last.threshold}',
                  style: t.type.bodyMedium.copyWith(color: t.colors.ink2)),
            ]),
            const SizedBox(height: 5),
            KaalProgressBar(value: (p.count / p.challenge.tiers.last.threshold).clamp(0.0, 1.0),
                color: t.colors.successFg),
            const SizedBox(height: 4),
            Text(
              [
                if (p.reached != null) context.trf('{n} coins earned', {'n': p.reached!.points}),
                if (p.next != null)
                  context.trf('{n} more for {rp} coins', {'n': p.next!.threshold - p.count, 'rp': p.next!.points})
                else
                  context.tr('Top tier reached'),
              ].join(' · '),
              style: t.type.label.copyWith(color: t.colors.ink3),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Quest card ────────────────────────────────────────────────────────────────

class _QuestCard extends StatelessWidget {
  final Quest quest;
  final VoidCallback onTap;
  const _QuestCard({required this.quest, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    final c = questColor(context, quest);
    return KaalPressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: c.withAlpha(0x0F),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(width: 0.5, color: c.withAlpha(0x33)),
        ),
        child: Row(
          children: [
            _DoneMark(done: quest.done),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(questTitle(context, quest.kind),
                      style: t.type.bodyMedium.copyWith(color: t.colors.ink)),
                  const SizedBox(height: 2),
                  Text(questDescription(context, quest),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: t.type.label.copyWith(color: t.colors.ink3)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _Pills(quest: quest),
          ],
        ),
      ),
    );
  }
}

class _Pills extends ConsumerWidget {
  final Quest quest;
  const _Pills({required this.quest});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = KaalTheme.of(context).colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (ref.watch(isProProvider)) ...[
          KaalPill(label: context.trf('+{n} coins', {'n': quest.xp}), color: colors.accent),
          const SizedBox(height: 4),
        ],
        KaalPill(label: context.trf('{n} min', {'n': quest.minutes}), color: colors.ink3),
      ],
    );
  }
}

class _DoneMark extends StatelessWidget {
  final bool done;
  const _DoneMark({required this.done});

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    return Container(
      width: 20, height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? colors.successFg : Colors.transparent,
        border: Border.all(width: 1.5, color: done ? colors.successFg : colors.bdr2),
      ),
      child: done ? const Icon(Icons.check_rounded, size: 14, color: Colors.white) : null,
    );
  }
}

// ── Detail (sheet on phones, right pane on wide screens) ──────────────────────

class _QuestSheet extends ConsumerWidget {
  final QuestKind kind;
  const _QuestSheet({required this.kind});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = KaalTheme.of(context).colors;
    final quest = ref.watch(dailyQuestsProvider).valueOrNull?.where((q) => q.kind == kind).firstOrNull;
    final safeBottom = MediaQuery.of(context).padding.bottom;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: KaalSheetSurface(
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: EdgeInsets.fromLTRB(18, 16, 18, 16 + safeBottom),
          decoration: BoxDecoration(
            color: colors.surf,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(width: 0.5, color: colors.bdr),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36, height: 4,
                  decoration: BoxDecoration(color: colors.bdr2, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              if (quest != null) _QuestDetail(quest: quest, closeFirst: true),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuestDetail extends ConsumerWidget {
  final Quest quest;
  final bool closeFirst;
  const _QuestDetail({required this.quest, this.closeFirst = false});

  String _why(QuestKind k) => switch (k) {
        QuestKind.q2Task   => 'Important, not urgent: the work that moves your life forward.',
        QuestKind.habit    => 'Small daily wins build the streak.',
        QuestKind.focus    => 'One uninterrupted block of deep work.',
        QuestKind.goalTask => 'This task is linked to one of your goals.',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = KaalTheme.of(context);
    final c = questColor(context, quest);
    final (label, route) = switch (quest.kind) {
      QuestKind.habit => ('Open habit', '${KaalRoutes.habitsDetail}/${quest.habitId}'),
      QuestKind.focus => ('Start focus', KaalRoutes.pomodoro),
      _ => ('Open task', '${KaalRoutes.focus}/taskdetail/${quest.taskId}'),
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _DoneMark(done: quest.done),
            const SizedBox(width: 10),
            Expanded(child: Text(questTitle(context, quest.kind),
                style: t.type.section.copyWith(color: t.colors.ink))),
          ],
        ),
        const SizedBox(height: 8),
        if (quest.subject.isNotEmpty || quest.kind == QuestKind.focus)
          Text(questDescription(context, quest), style: t.type.body.copyWith(color: t.colors.ink)),
        const SizedBox(height: 4),
        Text(context.tr(_why(quest.kind)), style: t.type.label.copyWith(color: t.colors.ink3)),
        const SizedBox(height: 12),
        Row(children: [
          if (ref.watch(isProProvider)) ...[
            KaalPill(label: context.trf('+{n} coins', {'n': quest.xp}), color: t.colors.accent),
            const SizedBox(width: 6),
          ],
          KaalPill(label: context.trf('{n} min', {'n': quest.minutes}), color: t.colors.ink3),
          const SizedBox(width: 6),
          if (quest.done) KaalPill(label: context.tr('Done'), color: t.colors.successFg),
        ]),
        if (quest.kind == QuestKind.focus) ...[
          const SizedBox(height: 12),
          KaalProgressBar(value: quest.progress, color: c),
        ],
        const SizedBox(height: 16),
        if (!quest.done)
          KaalPressable(
            onTap: () {
              if (closeFirst) Navigator.of(context).pop();
              context.go(route);
            },
            child: Container(
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.withAlpha(0x12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(width: 0.5, color: c.withAlpha(0x33)),
              ),
              child: Text(context.tr(label),
                  style: t.type.bodyMedium.copyWith(color: t.colors.textOrPlain(c))),
            ),
          ),
      ],
    );
  }
}

// ── Loading / empty / error ───────────────────────────────────────────────────

class _Loading extends StatelessWidget {
  const _Loading();
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 20, height: 20,
        child: CircularProgressIndicator(strokeWidth: 2, color: KaalTheme.of(context).colors.ink3),
      );
}

class _Message extends StatelessWidget {
  final String text;
  const _Message({required this.text});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
      child: Align(
        alignment: Alignment.topCenter,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(width: 0.5, color: t.colors.bdr),
          ),
          child: Text(text, textAlign: TextAlign.center,
              style: TextStyle(fontFamily: t.fontFamily, fontSize: 15, color: t.colors.ink3, height: 1.35)),
        ),
      ),
    );
  }
}
