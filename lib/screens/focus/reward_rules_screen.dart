import 'package:flutter/material.dart';

import '../../l10n/app_l10n.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/kaal_sub_header.dart';
import '../../widgets/tinted_card.dart';

/// How Coins are earned and spent. Mirrors migration 036.
class RewardRulesScreen extends StatelessWidget {
  const RewardRulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    Widget line(String text) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(text, style: t.type.body.copyWith(color: t.colors.ink2, height: 1.35)),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KaalSubHeader(title: context.tr('How rewards work'), subtitle: context.tr('Coins and who pays')),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
            children: [
              CardSection(title: context.tr('HOW YOU EARN'), children: [
                line(context.tr('Finish a task or a habit and get 5 coins.')),
                line(context.tr('Up to 350 coins a month from tasks and habits.')),
                line(context.tr('Habit check-ins pay only if they sync within 2 days.')),
                line(context.tr('Coins are never cash. They cannot be withdrawn, transferred or sold.')),
              ]),
              const SizedBox(height: 10),
              CardSection(title: context.tr('SPENDING COINS'), children: [
                line(context.tr('With the Pro plan, coins can be swapped for partner goods.')),
                line(context.tr('Each offer says who funds it — the merchant, a sponsor or an affiliate partner — and its own terms, region and expiry.')),
                line(context.tr('A discount is never shown as a free product.')),
                line(context.tr('Each offer can be redeemed once per account. Accounts must be at least 7 days old to redeem.')),
              ]),
            ],
          ),
        ),
      ],
    );
  }
}
