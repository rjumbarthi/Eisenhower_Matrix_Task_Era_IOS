import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/providers/ai_access_provider.dart' show isProProvider;
import '../../data/providers/community_provider.dart';
import '../../data/providers/rewards_provider.dart';
import '../../data/providers/xp_provider.dart';
import '../../routing/routes.dart';
import '../../l10n/app_l10n.dart';
import '../../services/analytics_service.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/kaal_pill.dart';
import '../../widgets/kaal_pressable.dart';
import '../../widgets/kaal_sheet.dart';
import '../../widgets/kaal_sub_header.dart';
import '../../widgets/tinted_card.dart';
import 'community_screen.dart' show ShareToCommunityButton;

/// Phase 8: spend XP on partner goods. Reached from the RP
/// figure on Profile, only while the `rewards` app flag is on.
class RewardsScreen extends ConsumerStatefulWidget {
  const RewardsScreen({super.key});
  @override
  ConsumerState<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends ConsumerState<RewardsScreen> {
  String? _category; // null = all

  @override
  Widget build(BuildContext context) {
    // Spendable Coin balance (023); spending never lowers the level (027).
    final xp = ref.watch(totalXpProvider).value ?? 0;
    final isPro = ref.watch(isProProvider);
    final offers = ref.watch(offersProvider);
    final cats = ref.watch(offerCategoriesProvider).valueOrNull ?? const {};
    final habitCats = ref.watch(myHabitCategoriesProvider);
    final mine = ref.watch(myRedemptionsProvider).valueOrNull ?? const [];
    final t = KaalTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KaalSubHeader(title: context.tr('Rewards'), subtitle: context.trf('{n} coins to spend', {'n': xp})),
        Expanded(
          child: offers.when(
            loading: () => const Center(child: _Spinner()),
            error: (_, _) => _Message(text: context.tr("Couldn't load rewards")),
            data: (list) {
              final present = {for (final o in list) o.category}.toList();
              final shown = [for (final o in list) if (_category == null || o.category == _category) o];
              final forYou = offersForHabits(list, cats, habitCats, xp);
              String catLabel(String id) => context.tr(cats[id]?.$1 ?? (id == 'other' ? 'Other' : id));
              return ListView(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
                children: [
                  if (mine.isEmpty) ...[const _HowItWorks(), const SizedBox(height: 12)],
                  if (list.isEmpty) _Message(text: context.tr('No rewards available yet. Keep earning — your points are saved until they arrive.')),
                  if (forYou.isNotEmpty && _category == null) ...[
                    _Caps(context.tr('FOR YOUR HABITS')),
                    _OfferGrid(offers: forYou, xp: xp, locked: !isPro, onOpen: (o) => _open(context, o)),
                    const SizedBox(height: 4),
                    _Caps(context.tr('ALL REWARDS')),
                  ],
                  if (present.length > 1) ...[
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final id in [null, ...present])
                        GestureDetector(
                          onTap: () => setState(() => _category = id),
                          child: KaalPill(label: id == null ? context.tr('All') : catLabel(id),
                              color: _category == id ? t.colors.accent : t.colors.ink3),
                        ),
                    ]),
                    const SizedBox(height: 10),
                  ],
                  _OfferGrid(offers: shown, xp: xp, locked: !isPro, onOpen: (o) => _open(context, o)),
                  if (mine.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _Caps(context.tr('YOUR CODES')),
                    for (final r in mine) _CodeRow(r: r),
                  ],
                  const SizedBox(height: 16),
                  Wrap(alignment: WrapAlignment.center, spacing: 20, children: [
                    GestureDetector(
                      onTap: () => context.push(KaalRoutes.rewardRules),
                      child: Text(context.tr('How rewards work'),
                          style: t.type.bodyMedium.copyWith(color: t.colors.accent)),
                    ),
                    GestureDetector(
                      onTap: () => context.push(KaalRoutes.community),
                      child: Text(context.tr('Community'),
                          style: t.type.bodyMedium.copyWith(color: t.colors.accent)),
                    ),
                  ]),
                ],
              );
            },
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

/// Two cards per row; each card is half the screen width, so goods images are large.
class _OfferGrid extends StatelessWidget {
  final List<Offer> offers;
  final num xp;
  final bool locked;
  final ValueChanged<Offer> onOpen;
  const _OfferGrid({required this.offers, required this.xp, required this.locked, required this.onOpen});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        final w = (box.maxWidth - 8) / 2;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in offers)
            SizedBox(
              width: w,
              child: _OfferCard(offer: o, side: w - 16, affordable: xp >= o.rpCost, locked: locked, onTap: () => onOpen(o)),
            ),
        ]);
      });
}

class _OfferCard extends StatelessWidget {
  final Offer offer;
  final double side;
  final bool affordable;
  /// Free / Basic: the offer is a preview; claiming and partner links need Pro.
  final bool locked;
  final VoidCallback onTap;
  const _OfferCard({required this.offer, required this.side, required this.affordable, required this.onTap, this.locked = false});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    const c = KaalColors.q2;
    final hasArt = offerArtAsset(offer) != null || offer.imageUrl != null;
    return KaalPressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: c.withAlpha(0x0F),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(width: 0.5, color: c.withAlpha(0x33)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          hasArt
              ? OfferArt(offer, size: side)
              : Container(
                  width: side, height: side, alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.withAlpha(0x12), borderRadius: BorderRadius.circular(14)),
                  child: Icon(Icons.card_giftcard_rounded, size: side * 0.35, color: c.withAlpha(0x99)),
                ),
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            child: Text(offer.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: t.type.bodyMedium.copyWith(color: t.colors.ink, height: 1.2)),
          ),
          const SizedBox(height: 2),
          SizedBox(
            height: 28,
            child: Text('${context.tr(offer.typeLabel)} · ${offer.merchant} · ${offerValueLine(context, offer)}',
                maxLines: 2, overflow: TextOverflow.ellipsis,
                style: t.type.label.copyWith(color: t.colors.ink3)),
          ),
          const SizedBox(height: 8),
          locked
              ? KaalPill(label: '🔒 PRO', color: t.colors.ink3)
              : offer.isAffiliate
              ? KaalPill(label: context.tr('Partner deal'), color: t.colors.successFg)
              : KaalPill(label: context.trf('{n} coins', {'n': offer.rpCost}),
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
  String? _code, _redemptionId, _error;

  static const _errorText = {
    'rewards_disabled': 'Rewards are not available right now.',
    'account_too_new': 'Rewards unlock 7 days after you create your account.',
    'offer_unavailable': 'This reward has ended.',
    'already_redeemed': 'You already redeemed this reward.',
    'insufficient_rp': 'Not enough reward points yet.',
    'insufficient_xp': 'Not enough coins yet.',
    'pro_required': 'Claiming goods needs the Pro plan.',
    'sold_out': 'This reward is sold out.',
    'region_unavailable': "This reward isn't available in your region.",
    'not_eligible': 'Complete the challenge this reward needs first.',
    'rate_limited': 'Too many tries. Wait a few minutes and try again.',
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
      final res = await redeemOffer(widget.offer.id, _key,
          region: widget.offer.regions.isEmpty ? null : WidgetsBinding.instance.platformDispatcher.locale.countryCode);
      ref.invalidate(myRedemptionsProvider);
      ref.invalidate(rpHistoryProvider);
      AnalyticsService.instance.capture('reward_redeemed',
          props: {'offer_id': widget.offer.id, 'rp_cost': widget.offer.rpCost});
      setState(() { _code = res.code; _redemptionId = res.redemptionId; });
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
            if (offerArtAsset(o) != null || o.imageUrl != null) ...[
              const SizedBox(height: 8),
              Center(child: OfferArt(o, size: 140)),
              const SizedBox(height: 8),
            ],
            Text('${context.tr(o.typeLabel)} · ${o.merchant} · ${offerValueLine(context, o)}',
                style: t.type.body.copyWith(color: t.colors.ink)),
            if (formatPrice(o.retailPrice, o.currency) case final retail?) ...[
              const SizedBox(height: 4),
              Text(context.trf('Retail price {p}', {'p': retail}),
                  style: t.type.label.copyWith(color: t.colors.ink3)),
            ],
            if (o.description != null) ...[
              const SizedBox(height: 4),
              Text(o.description!, style: t.type.label.copyWith(color: t.colors.ink3)),
            ],
            for (final (label, text) in [
              ('Disclosure', o.disclosure), ('How to use', o.instructions), ('Terms', o.terms),
            ])
              if (text != null && text.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(context.tr(label), style: t.type.label.copyWith(color: t.colors.ink3)),
                Text(text, style: t.type.label.copyWith(color: t.colors.ink2)),
              ],
            const SizedBox(height: 8),
            Text(context.tr(const {
              'merchant': 'Funded by the merchant', 'sponsor': 'Funded by a sponsor',
              'affiliate': 'TaskEra may earn a commission', 'taskera': 'Funded by TaskEra',
            }[o.fundingSource] ?? 'Funded by the merchant'), style: t.type.label.copyWith(color: t.colors.ink3)),
            const SizedBox(height: 12),
            if (!o.isAffiliate)
              Row(children: [KaalPill(label: context.trf('{n} coins', {'n': o.rpCost}), color: c)]),
            const SizedBox(height: 16),
            if (_code != null) ...[
              Text(context.tr('Your code'), style: t.type.label.copyWith(color: t.colors.ink3)),
              const SizedBox(height: 4),
              SelectableText(_code!, style: t.type.section.copyWith(color: t.colors.ink)),
              const SizedBox(height: 12),
              _Button(label: context.tr('Copy code'), color: c,
                  onTap: () => Clipboard.setData(ClipboardData(text: _code!))),
              if (_redemptionId != null) ...[
                const SizedBox(height: 10),
                ShareToCommunityButton(share: () => shareClaim(_redemptionId!)),
              ],
            ] else ...[
              if (_error != null) ...[
                Text(context.tr(_error!), style: t.type.label.copyWith(color: t.colors.textOrPlain(KaalColors.q1))),
                const SizedBox(height: 8),
              ],
              // Marketplace is a Pro feature: Free / Basic see the offer locked.
              !ref.watch(isProProvider)
                  ? _Button(label: context.tr(o.isAffiliate ? 'Upgrade to Pro to open' : 'Upgrade to Pro to claim'),
                      color: c, onTap: () => context.push(KaalRoutes.paywall))
                  : o.isAffiliate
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

/// Three-step explainer for people who haven't redeemed anything yet.
class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    Widget step(int n, String title, String body, [Map<String, Object> args = const {}]) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 22, height: 22, alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 0.5, color: t.colors.accent)),
              child: Text('$n', style: t.type.label.copyWith(color: t.colors.accent)),
            ),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr(title), style: t.type.bodyMedium.copyWith(color: t.colors.ink)),
              const SizedBox(height: 2),
              Text(context.trf(body, args), style: t.type.body.copyWith(color: t.colors.ink2, height: 1.35)),
            ])),
          ]),
        );
    return CardSection(title: context.tr('HOW IT WORKS'), children: [
      step(1, 'Earn coins',
          'Finish a task or a habit and get 5 coins.'),
      step(2, 'Track it',
          'Up to 350 coins a month from tasks and habits.'),
      step(3, 'Spend it',
          'With the Pro plan, swap coins for goods from partners. Coins are never cash.'),
      const SizedBox(height: 12),
      GestureDetector(
        onTap: () => context.push(KaalRoutes.rewardRules),
        child: Text(context.tr('See all the rules'), style: t.type.bodyMedium.copyWith(color: t.colors.accent)),
      ),
    ]);
  }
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

/// What the user gets, for cards and the sheet. "Free" only via [Offer.isFree].
String offerValueLine(BuildContext context, Offer o) {
  if (o.isFree) return context.tr('Free');
  if (o.type == 'user_paid') {
    return context.trf('You pay {p}', {'p': formatPrice(o.userPrice, o.currency) ?? o.discount});
  }
  return o.discount;
}

/// Bundled illustration for the TEST goods (no photos exist yet), matched on the
/// title. A real partner `image_url` always wins.
String? offerArtAsset(Offer o) {
  final t = o.title.toLowerCase();
  if (t.contains('watch')) return 'assets/products/smartwatch.svg';
  if (t.contains('yoga')) return 'assets/products/yogamat.svg';
  if (t.contains('bottle')) return 'assets/products/waterbottle.svg';
  if (t.contains('shoe')) return 'assets/products/runningshoes.svg';
  return null;
}

class OfferArt extends StatelessWidget {
  final Offer offer;
  final double size;
  const OfferArt(this.offer, {super.key, required this.size});

  @override
  Widget build(BuildContext context) {
    final asset = offerArtAsset(offer);
    return ClipRRect(
      borderRadius: BorderRadius.circular(size > 80 ? 14 : 8),
      child: offer.imageUrl != null
          ? Image.network(offer.imageUrl!, width: size, height: size, fit: BoxFit.cover,
              errorBuilder: (_, _, _) => asset == null ? SizedBox(width: size, height: size) : SvgPicture.asset(asset, width: size, height: size))
          : SvgPicture.asset(asset!, width: size, height: size),
    );
  }
}
