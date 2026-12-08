import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/providers/rewards_provider.dart';
import '../../data/providers/xp_provider.dart';
import '../../l10n/app_l10n.dart';
import '../../services/analytics_service.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/kaal_pill.dart';
import '../../widgets/kaal_pressable.dart';
import '../../widgets/kaal_sheet.dart';
import '../../widgets/kaal_sub_header.dart';

/// Phase 8: spend Reward Points on partner discounts. Reached from the RP
/// figure on Profile, only while the `rewards` app flag is on.
class RewardsScreen extends ConsumerWidget {
  const RewardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rp = ref.watch(rpBalanceProvider).value ?? 0;
    final offers = ref.watch(offersProvider);
    final mine = ref.watch(myRedemptionsProvider).valueOrNull ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KaalSubHeader(title: context.tr('Rewards'), subtitle: context.trf('{n} RP available', {'n': rp})),
        Expanded(
          child: offers.when(
            loading: () => const Center(child: _Spinner()),
            error: (_, __) => _Message(text: context.tr("Couldn't load rewards")),
            data: (list) => ListView(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
              children: [
                if (list.isEmpty) _Message(text: context.tr('No rewards yet. Keep your streaks going.')),
                for (final o in list) ...[
                  _OfferCard(offer: o, affordable: rp >= o.rpCost, onTap: () => _open(context, o)),
                  const SizedBox(height: 8),
                ],
                if (mine.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _Caps(context.tr('YOUR CODES')),
                  for (final r in mine) _CodeRow(r: r),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _open(BuildContext context, Offer o) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: const Color(0xB3000000),
        builder: (_) => _RedeemSheet(offer: o),
      );
}

class _OfferCard extends StatelessWidget {
  final Offer offer;
  final bool affordable;
  final VoidCallback onTap;
  const _OfferCard({required this.offer, required this.affordable, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    const c = KaalColors.q2;
    return KaalPressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: c.withAlpha(0x0F),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(width: 0.5, color: c.withAlpha(0x33)),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(offer.title, style: t.type.bodyMedium.copyWith(color: t.colors.ink)),
              const SizedBox(height: 2),
              Text('${offer.merchant} · ${offer.discount}',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: t.type.label.copyWith(color: t.colors.ink3)),
            ]),
          ),
          const SizedBox(width: 8),
          offer.isAffiliate
              ? KaalPill(label: context.tr('Partner deal'), color: t.colors.successFg)
              : KaalPill(label: context.trf('{n} RP', {'n': offer.rpCost}),
                  color: affordable ? t.colors.accent : t.colors.ink3),
        ]),
      ),
    );
  }
}

/// Confirm → redeem → show the code. One idempotency key per sheet, so a
/// retry after a dropped response returns the same code instead of paying twice.
class _RedeemSheet extends ConsumerStatefulWidget {
  final Offer offer;
  const _RedeemSheet({required this.offer});
  @override
  ConsumerState<_RedeemSheet> createState() => _RedeemSheetState();
}

class _RedeemSheetState extends ConsumerState<_RedeemSheet> {
  final _key = newIdempotencyKey();
  bool _busy = false;
  String? _code, _error;

  static const _errorText = {
    'rewards_disabled': 'Rewards are not available right now.',
    'account_too_new': 'Rewards unlock 7 days after you create your account.',
    'offer_unavailable': 'This reward has ended.',
    'already_redeemed': 'You already redeemed this reward.',
    'insufficient_rp': 'Not enough reward points yet.',
    'sold_out': 'This reward is sold out.',
    'network': 'Something went wrong. Try again.',
  };

  Future<void> _openDeal() async {
    setState(() { _busy = true; _error = null; });
    try {
      final url = await openAffiliateOffer(widget.offer.id);
      AnalyticsService.instance.capture('partner_deal_opened', props: {'offer_id': widget.offer.id});
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } on RedeemFailure catch (e) {
      setState(() => _error = _errorText[e.code]);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _redeem() async {
    setState(() { _busy = true; _error = null; });
    try {
      final code = await redeemOffer(widget.offer.id, _key);
      ref.invalidate(myRedemptionsProvider);
      AnalyticsService.instance.capture('reward_redeemed',
          props: {'offer_id': widget.offer.id, 'rp_cost': widget.offer.rpCost});
      setState(() => _code = code);
    } on RedeemFailure catch (e) {
      setState(() => _error = _errorText[e.code]);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    final o = widget.offer;
    final c = t.colors.accent;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: KaalSheetSurface(
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: EdgeInsets.fromLTRB(18, 18, 18, 16 + MediaQuery.of(context).padding.bottom),
          decoration: BoxDecoration(
            color: t.colors.surf,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(width: 0.5, color: t.colors.bdr),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(o.title, style: t.type.section.copyWith(color: t.colors.ink)),
            const SizedBox(height: 4),
            Text('${o.merchant} · ${o.discount}', style: t.type.body.copyWith(color: t.colors.ink)),
            if (o.description != null) ...[
              const SizedBox(height: 4),
              Text(o.description!, style: t.type.label.copyWith(color: t.colors.ink3)),
            ],
            const SizedBox(height: 12),
            if (!o.isAffiliate)
              Row(children: [KaalPill(label: context.trf('{n} RP', {'n': o.rpCost}), color: c)]),
            const SizedBox(height: 16),
            if (_code != null) ...[
              Text(context.tr('Your code'), style: t.type.label.copyWith(color: t.colors.ink3)),
              const SizedBox(height: 4),
              SelectableText(_code!, style: t.type.section.copyWith(color: t.colors.ink)),
              const SizedBox(height: 12),
              _Button(label: context.tr('Copy code'), color: c,
                  onTap: () => Clipboard.setData(ClipboardData(text: _code!))),
            ] else ...[
              if (_error != null) ...[
                Text(context.tr(_error!), style: t.type.label.copyWith(color: t.colors.textOrPlain(KaalColors.q1))),
                const SizedBox(height: 8),
              ],
              o.isAffiliate
                  ? _Button(label: context.tr('Open deal'), color: c, onTap: _busy ? null : _openDeal)
                  : _Button(label: context.tr(_busy ? 'Redeeming…' : 'Redeem'), color: c,
                      onTap: _busy ? null : _redeem),
            ],
          ]),
        ),
      ),
    );
  }
}

class _Button extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback? onTap;
  const _Button({required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return KaalPressable(
      onTap: onTap ?? () {},
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withAlpha(0x12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(width: 0.5, color: color.withAlpha(0x33)),
        ),
        child: Text(label, style: t.type.bodyMedium.copyWith(color: t.colors.textOrPlain(color))),
      ),
    );
  }
}

class _CodeRow extends StatelessWidget {
  final Redemption r;
  const _CodeRow({required this.r});
  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      child: Row(children: [
        Expanded(child: Text(r.offerTitle, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: t.type.body.copyWith(color: t.colors.ink))),
        SelectableText(r.code, style: t.type.bodyMedium.copyWith(color: t.colors.ink2)),
      ]),
    );
  }
}

class _Caps extends StatelessWidget {
  final String text;
  const _Caps(this.text);
  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 4),
      child: Text(text, style: TextStyle(fontFamily: t.fontFamily, fontSize: 9,
          fontWeight: FontWeight.w700, letterSpacing: 0.5, color: t.colors.ink3, height: 1)),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();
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
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(width: 0.5, color: t.colors.bdr),
      ),
      child: Text(text, textAlign: TextAlign.center,
          style: TextStyle(fontFamily: t.fontFamily, fontSize: 15, color: t.colors.ink3, height: 1.35)),
    );
  }
}
