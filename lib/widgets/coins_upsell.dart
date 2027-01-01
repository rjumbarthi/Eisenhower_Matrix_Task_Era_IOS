import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/providers/xp_provider.dart';
import '../l10n/app_l10n.dart';
import '../routing/routes.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_theme.dart';

/// Shown where Pro-only Coins/level would be: one tinted card, taps to the paywall.
class CoinsUpsell extends StatelessWidget {
  const CoinsUpsell({super.key});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return Semantics(button: true, child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => context.push('${KaalRoutes.paywall}?from=coins'),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: KaalColors.acc.withAlpha(0x12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(width: 0.5, color: KaalColors.acc.withAlpha(0x33)),
        ),
        child: Row(children: [
          Expanded(
            child: Text(context.tr('Earn coins and redeem them in the marketplace with Pro'),
                style: TextStyle(fontFamily: t.fontFamily, fontSize: 12, fontWeight: FontWeight.w600,
                    color: t.colors.ink, height: 1.3)),
          ),
          Icon(Icons.chevron_right_rounded, size: 18, color: t.colors.ink3),
        ]),
      ),
    ));
  }
}

/// The one Coins element outside the marketplace: the balance, tap to redeem.
class CoinBalanceCard extends ConsumerWidget {
  const CoinBalanceCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(coinsVisibleProvider)) return const CoinsUpsell();
    final t = KaalTheme.of(context);
    final coins = ref.watch(totalXpProvider).valueOrNull ?? 0;
    return Semantics(button: true, child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => context.push(KaalRoutes.rewards),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: KaalColors.acc.withAlpha(0x12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(width: 0.5, color: KaalColors.acc.withAlpha(0x33)),
        ),
        child: Row(children: [
          Expanded(
            child: Text(context.trf('{n} coins to spend', {'n': coins}),
                style: TextStyle(fontFamily: t.fontFamily, fontSize: 13, fontWeight: FontWeight.w700,
                    color: t.colors.ink, height: 1.3)),
          ),
          Icon(Icons.card_giftcard_rounded, size: 18, color: t.colors.ink3),
        ]),
      ),
    ));
  }
}
