import 'package:flutter/material.dart';

import '../../domain/progression/habit_categories.dart';
import '../../domain/rewards/challenges.dart';
import '../../l10n/app_l10n.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/kaal_sub_header.dart';
import '../../widgets/tinted_card.dart';

/// Reward Transparency Center: how Coins are earned and spent. Rendered
/// from the same rule mirrors the app uses (habit_categories.dart,
/// challenges.dart), so it never promises anything the server doesn't do.
class RewardRulesScreen extends StatelessWidget {
  const RewardRulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    Widget line(String text) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(text, style: t.type.body.copyWith(color: t.colors.ink2, height: 1.35)),
        );
    Widget row(String left, String right) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Expanded(child: Text(left, style: t.type.body.copyWith(color: t.colors.ink))),
            Text(right, style: t.type.bodyMedium.copyWith(color: t.colors.ink2)),
          ]),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KaalSubHeader(title: context.tr('How rewards work'), subtitle: context.tr('Coins, challenges and who pays')),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
            children: [
              CardSection(title: context.tr('COINS — LEVELS AND SKILLS'), children: [
                line(context.tr('Coins are never cash. They cannot be withdrawn, transferred or sold.')),
                for (final c in kHabitCategories)
                  row('${c.emoji} ${context.tr(c.label)}', context.trf('{n} coins', {'n': c.xp})),
                row(context.tr('Task done (by quadrant)'), context.trf('{n} coins', {'n': '2–15'})),
                row(context.tr('Focus minute (max 60 per session)'), context.tr('1 coin')),
                row(context.tr('Goal completed'), context.trf('{n} coins', {'n': 100})),
                line(context.tr('Daily limits: 150 coins from habits, 200 from tasks, 240 from focus.')),
                line(context.tr('One goal pays a day, once it is at least a day old. Habit check-ins pay only if they sync within 2 days.')),
              ]),
              const SizedBox(height: 10),
              CardSection(title: context.tr('BONUS COINS — WEEKLY CHALLENGES'), children: [
                for (final c in kChallenges) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(context.tr(c.title), style: t.type.bodyMedium.copyWith(color: t.colors.ink)),
                  ),
                  for (final tier in c.tiers)
                    row(
                      c.id == 'any'
                          ? context.trf('{n} active days in 30', {'n': tier.threshold})
                          : context.trf('{n} in a week', {'n': tier.threshold}),
                      context.trf('+{n} coins', {'n': tier.points})),
                ],
                line(context.tr('Only the highest tier counts: a week pays at most 20 coins for fitness and 10 coins for tasks.')),
                line(context.tr('One fitness session per day counts, so rest days cost nothing. Longer or harder workouts never earn more.')),
                line(context.tr('Priority tasks are Q2 or P1/P2 tasks finished at least an hour after you created them; up to 2 a day count.')),
                line(context.tr('Activity must sync within 2 days. Back-dated check-ins never earn bonus coins.')),
                line(context.tr('All activity is self-reported. TaskEra does not show a verified badge.')),
              ]),
              const SizedBox(height: 10),
              CardSection(title: context.tr('SPENDING COINS'), children: [
                line(context.tr('With the Pro plan, coins can be swapped for partner goods. Spending coins never lowers your level.')),
                line(context.tr('Each offer says who funds it — the merchant, a sponsor or an affiliate partner — and its own terms, region and expiry.')),
                line(context.tr('A discount is never shown as a free product.')),
                line(context.tr('Each offer can be redeemed once per account. Accounts must be at least 7 days old to redeem.')),
              ]),
              const SizedBox(height: 10),
              CardSection(title: context.tr('YOUR LEDGER'), children: [
                line(context.tr('Every challenge bonus is a row under CHALLENGE BONUSES on the Rewards screen. Tap a row to see why.')),
                line(context.tr('Something wrong? Contact support. Corrections appear as a new row; past rows are never edited.')),
              ]),
            ],
          ),
        ),
      ],
    );
  }
}
