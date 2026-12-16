import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/providers/ai_access_provider.dart' show isProProvider;
import '../../data/providers/community_provider.dart';
import '../../data/providers/rewards_provider.dart';
import '../../data/providers/xp_provider.dart';
import '../../routing/routes.dart';
import '../../l10n/app_l10n.dart';
import '../../services/analytics_service.dart';
import '../../services/coins_service.dart';
import '../../services/marketplace_orders_service.dart';
import '../../theme/kaal_colors.dart';
import '../../theme/kaal_theme.dart';
import '../../widgets/kaal_pill.dart';
import '../../widgets/kaal_pressable.dart';
import '../../widgets/kaal_sheet.dart';
import '../../widgets/kaal_sub_header.dart';
import '../../widgets/tinted_card.dart';
import 'community_screen.dart' show ShareToCommunityButton;

/// Phase 8: spend coins on partner goods. Reached from the RP figure on Profile.
class RewardsScreen extends ConsumerStatefulWidget {
  const RewardsScreen({super.key});
  @override
  ConsumerState<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends ConsumerState<RewardsScreen> {
  String? _category;
  int _monthlyEarned = 0;
  bool _canClaimBank = false;
  List<MarketplaceOrder> _myOrders = [];

  @override
  void initState() {
    super.initState();
    _loadLocalData();
  }

  Future<void> _loadLocalData() async {
    final earned = await CoinsService.instance.earnedThisMonth();
    final canClaim = await CoinsService.instance.canClaimFromBank();
    final orders = await MarketplaceOrdersService.instance.getOrders();
    if (mounted) {
      setState(() {
        _monthlyEarned = earned;
        _canClaimBank = canClaim;
        _myOrders = orders;
      });
    }
  }

  Future<void> _claimFromBank() async {
    final amount = await CoinsService.instance.claimFromBank();
    if (!mounted) return;
    if (amount > 0) {
      ref.invalidate(totalXpProvider);
      await _loadLocalData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.trf('+{n} coins claimed from community bank!', {'n': amount})),
          duration: const Duration(seconds: 2),
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final xp = ref.watch(totalXpProvider).value ?? 0;
    final isPro = ref.watch(isProProvider);
    final offers = ref.watch(offersProvider);
    final cats = ref.watch(offerCategoriesProvider).valueOrNull ?? const {};
    final habitCats = ref.watch(myHabitCategoriesProvider);
    final mine = ref.watch(myRedemptionsProvider).valueOrNull ?? const [];
    final t = KaalTheme.of(context);
    final capReached = isPro && _monthlyEarned >= CoinsService.monthlyCapPro;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KaalSubHeader(
          title: context.tr('Rewards'),
          subtitle: context.trf('{n} coins to spend', {'n': xp}),
        ),
        Expanded(
          child: offers.when(
            loading: () => const Center(child: _Spinner()),
            error: (_, _) =>
                _Message(text: context.tr("Couldn't load rewards")),
            data: (list) {
              final present = {for (final o in list) o.category}.toList();
              final shown = [
                for (final o in list)
                  if (_category == null || o.category == _category) o
              ];
              final forYou =
                  offersForHabits(list, cats, habitCats, xp);
              String catLabel(String id) => context
                  .tr(cats[id]?.$1 ?? (id == 'other' ? 'Other' : id));

              return ListView(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
                children: [
                  // ── Monthly cap progress (pro only) ──────────────────
                  if (isPro) ...[
                    _CapBanner(
                      earned: _monthlyEarned,
                      cap: CoinsService.monthlyCapPro,
                      capReached: capReached,
                      canClaimBank: _canClaimBank,
                      dailyClaimMax: CoinsService.bankClaimAmount,
                      onClaim: _claimFromBank,
                    ),
                    const SizedBox(height: 8),
                  ],

                  // ── How it works (first visit) ────────────────────────
                  if (_myOrders.isEmpty && mine.isEmpty) ...[
                    const _HowItWorks(),
                    const SizedBox(height: 12),
                  ],

                  if (list.isEmpty)
                    _Message(
                      text: context.tr(
                          'No rewards available yet. Keep earning — your points are saved until they arrive.'),
                    ),

                  // ── Filter chips (horizontal scroll) ──────────────────
                  if (present.isNotEmpty) ...[
                    _FilterChips(
                      present: present,
                      selected: _category,
                      catLabel: catLabel,
                      onSelect: (id) => setState(() => _category = id),
                      t: t,
                    ),
                    const SizedBox(height: 10),
                  ],

                  // ── For your habits section ───────────────────────────
                  if (forYou.isNotEmpty && _category == null) ...[
                    _Caps(context.tr('FOR YOUR HABITS')),
                    _OfferGrid(
                      offers: forYou,
                      xp: xp,
                      locked: !isPro,
                      onOpen: (o) => _open(context, o, isPro),
                    ),
                    const SizedBox(height: 4),
                    _Caps(context.tr('ALL REWARDS')),
                  ],

                  // ── Main offer grid ───────────────────────────────────
                  _OfferGrid(
                    offers: shown,
                    xp: xp,
                    locked: !isPro,
                    onOpen: (o) => _open(context, o, isPro),
                  ),

                  // ── Existing redemption codes (legacy) ───────────────
                  if (mine.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _Caps(context.tr('YOUR CODES')),
                    for (final r in mine) _CodeRow(r: r),
                  ],

                  // ── Local orders ──────────────────────────────────────
                  if (_myOrders.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _Caps(context.tr('YOUR ORDERS')),
                    for (final o in _myOrders)
                      _OrderRow(order: o),
                  ],

                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 20,
                    children: [
                      GestureDetector(
                        onTap: () => context.push(KaalRoutes.rewardRules),
                        child: Text(
                          context.tr('How rewards work'),
                          style: t.type.bodyMedium
                              .copyWith(color: t.colors.accent),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => context.push(KaalRoutes.community),
                        child: Text(
                          context.tr('Community'),
                          style: t.type.bodyMedium
                              .copyWith(color: t.colors.accent),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  void _open(BuildContext context, Offer o, bool isPro) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: const Color(0xB3000000),
        builder: (_) => o.isAffiliate
            ? _AffiliateSheet(offer: o)
            : _PlaceOrderSheet(
                offer: o,
                onOrderPlaced: () async {
                  await _loadLocalData();
                  ref.invalidate(totalXpProvider);
                },
              ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Monthly cap banner
// ─────────────────────────────────────────────────────────────────────────────

class _CapBanner extends StatelessWidget {
  final int earned, cap, dailyClaimMax;
  final bool capReached, canClaimBank;
  final VoidCallback onClaim;

  const _CapBanner({
    required this.earned,
    required this.cap,
    required this.capReached,
    required this.canClaimBank,
    required this.dailyClaimMax,
    required this.onClaim,
  });

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    final pct = (earned / cap).clamp(0.0, 1.0);
    final c = capReached ? KaalColors.q1 : t.colors.accent;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: c.withAlpha(0x0F),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(width: 0.5, color: c.withAlpha(0x33)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(
                context.trf(
                    'Earned this month: {n} / {cap} coins',
                    {'n': earned, 'cap': cap}),
                style: t.type.bodyMedium.copyWith(color: t.colors.ink),
              ),
            ),
            if (capReached)
              Text(
                context.tr('Cap reached'),
                style: t.type.label.copyWith(
                    color: t.colors.textOrPlain(KaalColors.q1)),
              ),
          ]),
          const SizedBox(height: 6),
          // Custom progress bar — no Material LinearProgressIndicator
          LayoutBuilder(builder: (_, box) {
            return Stack(children: [
              Container(
                height: 4,
                width: box.maxWidth,
                decoration: BoxDecoration(
                  color: t.colors.bdr,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Container(
                height: 4,
                width: box.maxWidth * pct,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ]);
          }),
          if (capReached) ...[
            const SizedBox(height: 8),
            Text(
              context.tr(
                  'You\'ve hit your monthly cap. Unused coins go to the community bank shared with your group.'),
              style:
                  t.type.label.copyWith(color: t.colors.ink2, height: 1.4),
            ),
            const SizedBox(height: 6),
            Text(
              context.trf(
                  'Claim up to {n} coins/day from your group\'s bank.',
                  {'n': dailyClaimMax}),
              style:
                  t.type.label.copyWith(color: t.colors.ink3, height: 1.4),
            ),
            const SizedBox(height: 8),
            _Button(
              label: canClaimBank
                  ? context.trf('Claim up to {n} coins today',
                      {'n': dailyClaimMax})
                  : context.tr('Already claimed today'),
              color: canClaimBank ? t.colors.accent : t.colors.ink3,
              onTap: canClaimBank ? onClaim : null,
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Horizontal scrollable filter chips
// ─────────────────────────────────────────────────────────────────────────────

class _FilterChips extends StatelessWidget {
  final List<String> present;
  final String? selected;
  final String Function(String) catLabel;
  final ValueChanged<String?> onSelect;
  final KaalThemeData t;

  const _FilterChips({
    required this.present,
    required this.selected,
    required this.catLabel,
    required this.onSelect,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(left: 2),
      child: Row(children: [
        for (final id in [null, ...present]) ...[
          GestureDetector(
            onTap: () => onSelect(id),
            child: KaalPill(
              label: id == null ? context.tr('All') : catLabel(id),
              color: selected == id ? t.colors.accent : t.colors.ink3,
            ),
          ),
          const SizedBox(width: 6),
        ],
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Offer grid
// ─────────────────────────────────────────────────────────────────────────────

class _OfferGrid extends StatelessWidget {
  final List<Offer> offers;
  final num xp;
  final bool locked;
  final ValueChanged<Offer> onOpen;
  const _OfferGrid(
      {required this.offers,
      required this.xp,
      required this.locked,
      required this.onOpen});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        final w = (box.maxWidth - 8) / 2;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in offers)
            SizedBox(
              width: w,
              child: _OfferCard(
                offer: o,
                side: w - 16,
                affordable: xp >= o.rpCost,
                locked: locked,
                onTap: () => onOpen(o),
              ),
            ),
        ]);
      });
}

class _OfferCard extends StatelessWidget {
  final Offer offer;
  final double side;
  final bool affordable, locked;
  final VoidCallback onTap;
  const _OfferCard(
      {required this.offer,
      required this.side,
      required this.affordable,
      required this.onTap,
      this.locked = false});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    const c = KaalColors.q2;
    return KaalPressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: c.withAlpha(0x0F),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(width: 0.5, color: c.withAlpha(0x33)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OfferArt(offer, size: side),
            const SizedBox(height: 8),
            SizedBox(
              height: 34,
              child: Text(offer.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.type.bodyMedium
                      .copyWith(color: t.colors.ink, height: 1.2)),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: 20,
              child: Text(
                offer.merchant,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.type.label.copyWith(color: t.colors.ink3),
              ),
            ),
            const SizedBox(height: 8),
            locked
                ? KaalPill(label: '🔒 PRO', color: t.colors.ink3)
                : offer.isAffiliate
                    ? KaalPill(
                        label: context.tr('Partner deal'),
                        color: t.colors.successFg)
                    : KaalPill(
                        label: context.trf('{n} coins', {'n': offer.rpCost}),
                        color: affordable
                            ? t.colors.accent
                            : t.colors.ink3),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Place Order sheet (physical goods — no code, real shipment)
// ─────────────────────────────────────────────────────────────────────────────

class _PlaceOrderSheet extends ConsumerStatefulWidget {
  final Offer offer;
  final VoidCallback onOrderPlaced;
  const _PlaceOrderSheet({required this.offer, required this.onOrderPlaced});
  @override
  ConsumerState<_PlaceOrderSheet> createState() => _PlaceOrderSheetState();
}

class _PlaceOrderSheetState extends ConsumerState<_PlaceOrderSheet> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _addr1 = TextEditingController();
  final _addr2 = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  final _country = TextEditingController();
  final _postal = TextEditingController();

  bool _showForm = false;
  bool _busy = false;
  bool _placed = false;

  @override
  void initState() {
    super.initState();
    _email.text =
        Supabase.instance.client.auth.currentUser?.email ?? '';
  }

  @override
  void dispose() {
    for (final c in [
      _name, _email, _addr1, _addr2, _city, _state, _country, _postal
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      final order = MarketplaceOrder(
        id: MarketplaceOrdersService.newId(),
        offerId: widget.offer.id,
        offerTitle: widget.offer.title,
        coinsCost: widget.offer.rpCost,
        email: _email.text.trim(),
        fullName: _name.text.trim(),
        addressLine1: _addr1.text.trim(),
        addressLine2: _addr2.text.trim().isEmpty ? null : _addr2.text.trim(),
        city: _city.text.trim(),
        state: _state.text.trim(),
        country: _country.text.trim(),
        postalCode: _postal.text.trim(),
        createdAt: DateTime.now(),
      );
      await MarketplaceOrdersService.instance.saveOrder(order);
      // Best-effort: spend coins via Supabase function
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid != null) {
        Supabase.instance.client.rpc('spend_coins', params: {
          'p_user_id': uid,
          'p_amount': widget.offer.rpCost,
          'p_reason': 'order_${order.id}',
        }).catchError((_) {});
      }
      AnalyticsService.instance.capture('marketplace_order_placed',
          props: {'offer_id': widget.offer.id, 'coins': widget.offer.rpCost});
      setState(() { _placed = true; _busy = false; });
      widget.onOrderPlaced();
    } catch (_) {
      setState(() => _busy = false);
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
          padding: EdgeInsets.fromLTRB(
              18, 18, 18, 16 + MediaQuery.of(context).padding.bottom),
          decoration: BoxDecoration(
            color: t.colors.surf,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(width: 0.5, color: t.colors.bdr),
          ),
          child: SingleChildScrollView(
            child: _placed ? _SuccessView(offer: o, t: t) : _buildContent(context, t, o, c),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, KaalThemeData t, Offer o, Color c) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(o.title,
            style: t.type.section.copyWith(color: t.colors.ink)),
        const SizedBox(height: 10),
        // Tappable image — tap for full-screen
        GestureDetector(
          onTap: () => _showFullArt(context, o),
          child: Center(child: OfferArt(o, size: 200)),
        ),
        const SizedBox(height: 4),
        Center(
          child: Text(
            context.tr('Tap image to enlarge'),
            style: t.type.label.copyWith(color: t.colors.ink3),
          ),
        ),
        if (o.description != null) ...[
          const SizedBox(height: 8),
          Text(o.description!,
              style: t.type.label.copyWith(color: t.colors.ink3)),
        ],
        const SizedBox(height: 8),
        Text(
          context.tr(
              'TaskEra will ship this item to your address. No payment required — coins are deducted automatically.'),
          style: t.type.label.copyWith(color: t.colors.ink2, height: 1.4),
        ),
        const SizedBox(height: 10),
        Row(children: [
          KaalPill(
              label: context.trf('{n} coins', {'n': o.rpCost}),
              color: c),
          const SizedBox(width: 8),
          KaalPill(
              label: context.tr('Free shipping'),
              color: t.colors.successFg),
        ]),
        const SizedBox(height: 4),
        Text(
          context.tr('Shipping covered by TaskEra — no extra charge.'),
          style: t.type.label.copyWith(color: t.colors.ink3, height: 1.35),
        ),
        const SizedBox(height: 14),
        if (!_showForm)
          _Button(
            label: context.tr('Place Order'),
            color: c,
            onTap: () => setState(() => _showForm = true),
          )
        else ...[
          _Caps(context.tr('SHIPPING DETAILS')),
          const SizedBox(height: 8),
          Form(
            key: _formKey,
            child: Column(children: [
              _Field(ctrl: _name, label: context.tr('Full name'), required: true),
              _Field(ctrl: _email, label: context.tr('Email'), required: true,
                  keyboardType: TextInputType.emailAddress),
              _Field(ctrl: _addr1, label: context.tr('Address line 1'), required: true),
              _Field(ctrl: _addr2, label: context.tr('Address line 2 (optional)')),
              Row(children: [
                Expanded(child: _Field(ctrl: _city, label: context.tr('City'), required: true)),
                const SizedBox(width: 8),
                Expanded(child: _Field(ctrl: _state, label: context.tr('State / Province'), required: true)),
              ]),
              Row(children: [
                Expanded(child: _Field(ctrl: _country, label: context.tr('Country'), required: true)),
                const SizedBox(width: 8),
                Expanded(child: _Field(ctrl: _postal, label: context.tr('Postal code'), required: true)),
              ]),
            ]),
          ),
          const SizedBox(height: 14),
          _Button(
            label: context.tr(_busy ? 'Placing order…' : 'Confirm order'),
            color: c,
            onTap: _busy ? null : _submit,
          ),
        ],
      ],
    );
  }

  void _showFullArt(BuildContext context, Offer o) => showDialog<void>(
        context: context,
        barrierColor: const Color(0xE6000000),
        builder: (_) => GestureDetector(
          onTap: () => Navigator.pop(_),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: OfferArt(o,
                  size: MediaQuery.of(context).size.width - 48),
            ),
          ),
        ),
      );
}

class _SuccessView extends StatelessWidget {
  final Offer offer;
  final KaalThemeData t;
  const _SuccessView({required this.offer, required this.t});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 20),
        Icon(Icons.check_circle_outline_rounded,
            color: t.colors.successFg, size: 48),
        const SizedBox(height: 12),
        Text(
          context.tr('Order placed!'),
          style: t.type.section.copyWith(color: t.colors.ink),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          context.tr(
              'TaskEra will process and ship your item. You\'ll be notified by email.'),
          style: t.type.body.copyWith(color: t.colors.ink2, height: 1.4),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Affiliate sheet (partner deals, no order form)
// ─────────────────────────────────────────────────────────────────────────────

class _AffiliateSheet extends ConsumerStatefulWidget {
  final Offer offer;
  const _AffiliateSheet({required this.offer});
  @override
  ConsumerState<_AffiliateSheet> createState() => _AffiliateSheetState();
}

class _AffiliateSheetState extends ConsumerState<_AffiliateSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _openDeal() async {
    setState(() { _busy = true; _error = null; });
    try {
      final url = await openAffiliateOffer(widget.offer.id);
      AnalyticsService.instance.capture('partner_deal_opened',
          props: {'offer_id': widget.offer.id});
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } on RedeemFailure catch (e) {
      setState(() => _error = _errorText[e.code]);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const _errorText = {
    'rewards_disabled': 'Rewards are not available right now.',
    'pro_required': 'Claiming goods needs the Pro plan.',
    'network': 'Something went wrong. Try again.',
  };

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    final o = widget.offer;
    final c = t.colors.accent;
    final isPro = ref.watch(isProProvider);

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: KaalSheetSurface(
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: EdgeInsets.fromLTRB(
              18, 18, 18, 16 + MediaQuery.of(context).padding.bottom),
          decoration: BoxDecoration(
            color: t.colors.surf,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(width: 0.5, color: t.colors.bdr),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(o.title,
                  style: t.type.section.copyWith(color: t.colors.ink)),
              const SizedBox(height: 10),
              Center(child: OfferArt(o, size: 200)),
              if (o.description != null) ...[
                const SizedBox(height: 8),
                Text(o.description!,
                    style: t.type.label.copyWith(color: t.colors.ink3)),
              ],
              const SizedBox(height: 8),
              Text(
                o.merchant,
                style: t.type.body.copyWith(color: t.colors.ink2),
              ),
              const SizedBox(height: 12),
              if (_error != null) ...[
                Text(context.tr(_error!),
                    style: t.type.label.copyWith(
                        color: t.colors.textOrPlain(KaalColors.q1))),
                const SizedBox(height: 8),
              ],
              !isPro
                  ? _Button(
                      label: context.tr('Upgrade to Pro to open'),
                      color: c,
                      onTap: () => context.push(KaalRoutes.paywall))
                  : _Button(
                      label: context.tr(_busy ? 'Opening…' : 'Open deal'),
                      color: c,
                      onTap: _busy ? null : _openDeal),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Local order row
// ─────────────────────────────────────────────────────────────────────────────

class _OrderRow extends StatelessWidget {
  final MarketplaceOrder order;
  const _OrderRow({required this.order});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(order.offerTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.type.body.copyWith(color: t.colors.ink)),
            Text(
              '${order.city}, ${order.country} · ${order.coinsCost} coins',
              style: t.type.label.copyWith(color: t.colors.ink3),
            ),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: t.colors.successFg.withAlpha(0x18),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            context.tr(order.status == 'pending' ? 'Pending' : order.status),
            style: t.type.label.copyWith(color: t.colors.successFg),
          ),
        ),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Legacy code row (kept for existing redemptions)
// ─────────────────────────────────────────────────────────────────────────────

class _CodeRow extends StatelessWidget {
  final Redemption r;
  const _CodeRow({required this.r});
  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      child: Row(children: [
        Expanded(
          child: Text(r.offerTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.type.body.copyWith(color: t.colors.ink)),
        ),
        SelectableText(r.code,
            style: t.type.bodyMedium.copyWith(color: t.colors.ink2)),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Shared small widgets
// ─────────────────────────────────────────────────────────────────────────────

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
        child: Text(label,
            style:
                t.type.bodyMedium.copyWith(color: t.colors.textOrPlain(color))),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController ctrl;
  final String label;
  final bool required;
  final TextInputType? keyboardType;
  const _Field(
      {required this.ctrl,
      required this.label,
      this.required = false,
      this.keyboardType});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextFormField(
        controller: ctrl,
        keyboardType: keyboardType,
        style: t.type.body.copyWith(color: t.colors.ink),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: t.type.label.copyWith(color: t.colors.ink3),
          filled: true,
          fillColor: t.colors.surf2,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: t.colors.bdr, width: 0.5),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: t.colors.bdr, width: 0.5),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: t.colors.accent, width: 1),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        validator: required
            ? (v) => (v == null || v.trim().isEmpty)
                ? context.tr('Required')
                : null
            : null,
      ),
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
      child: Text(text,
          style: TextStyle(
              fontFamily: t.fontFamily,
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: t.colors.ink3,
              height: 1)),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
            strokeWidth: 2, color: KaalTheme.of(context).colors.ink3),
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
      child: Text(text,
          textAlign: TextAlign.center,
          style: TextStyle(
              fontFamily: t.fontFamily,
              fontSize: 15,
              color: t.colors.ink3,
              height: 1.35)),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// How it works (updated for real coin economy)
// ─────────────────────────────────────────────────────────────────────────────

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    Widget step(int n, String title, String body,
            [Map<String, Object> args = const {}]) =>
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border:
                      Border.all(width: 0.5, color: t.colors.accent)),
              child: Text('$n',
                  style: t.type.label.copyWith(color: t.colors.accent)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.tr(title),
                        style: t.type.bodyMedium
                            .copyWith(color: t.colors.ink)),
                    const SizedBox(height: 2),
                    Text(context.trf(body, args),
                        style: t.type.body
                            .copyWith(color: t.colors.ink2, height: 1.35)),
                  ]),
            ),
          ]),
        );
    return CardSection(title: context.tr('HOW IT WORKS'), children: [
      step(1, 'Earn coins',
          'Complete tasks to earn 5 (Q1), 3 (Q2), 2 (Q3), or 1 (Q4) coin. Each habit check-in earns 1 coin. Pro plan only.'),
      step(2, 'Monthly cap',
          'Up to {cap} coins per month. Unused coins go to the community bank shared with your group.',
          {'cap': CoinsService.monthlyCapPro}),
      step(3, 'Daily bank claim',
          'Once your cap is hit, claim up to {n} coins/day from your group\'s bank.',
          {'n': CoinsService.bankClaimAmount}),
      step(4, 'Place an order',
          'Spend coins on goods — no payment needed. Enter your address and TaskEra ships it to you.'),
      const SizedBox(height: 12),
      GestureDetector(
        onTap: () => context.push(KaalRoutes.rewardRules),
        child: Text(context.tr('See all the rules'),
            style:
                t.type.bodyMedium.copyWith(color: t.colors.accent)),
      ),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// OfferArt — product image with brand carousel fallback
// ─────────────────────────────────────────────────────────────────────────────

String offerValueLine(BuildContext context, Offer o) {
  if (o.isFree) return context.tr('Free');
  if (o.type == 'user_paid') {
    return context.trf(
        'You pay {p}', {'p': formatPrice(o.userPrice, o.currency) ?? o.discount});
  }
  return o.discount;
}

class _BrandData {
  final String brand, product, imgUrl;
  final IconData icon;
  final Color color;
  const _BrandData(this.brand, this.product, this.icon, this.color, this.imgUrl);
}

List<_BrandData>? _brandsFor(Offer o) {
  final t = o.title.toLowerCase();
  if (t.contains('watch')) return const [
    _BrandData('Apple', 'Watch Series 10', Icons.watch_rounded, Color(0xFF1D1D1F),
        'https://images.unsplash.com/photo-1546868871-7041f2a55e12?w=400&q=80'),
    _BrandData('Samsung', 'Galaxy Watch 7', Icons.watch_rounded, Color(0xFF1428A0),
        'https://images.unsplash.com/photo-1523275335684-37898b6baf30?w=400&q=80'),
    _BrandData('Garmin', 'Venu 3S', Icons.watch_rounded, Color(0xFF007DC3),
        'https://images.unsplash.com/photo-1508685096489-7aacd43bd3b1?w=400&q=80'),
  ];
  if (t.contains('yoga')) return const [
    _BrandData('Lululemon', 'The Mat 5mm', Icons.self_improvement_rounded, Color(0xFF1A1A1A),
        'https://images.unsplash.com/photo-1601925228884-ce4e01b02e01?w=400&q=80'),
    _BrandData('Manduka', 'PRO Yoga Mat', Icons.self_improvement_rounded, Color(0xFF363636),
        'https://images.unsplash.com/photo-1544367567-0f2fcb009e0b?w=400&q=80'),
    _BrandData('Gaiam', 'Premium 6mm', Icons.self_improvement_rounded, Color(0xFF2E7D32),
        'https://images.unsplash.com/photo-1483721310020-03333e577078?w=400&q=80'),
  ];
  if (t.contains('bottle')) return const [
    _BrandData('Yeti', 'Rambler 36oz', Icons.local_drink_rounded, Color(0xFFC41230),
        'https://images.unsplash.com/photo-1602143407151-7111542de6e8?w=400&q=80'),
    _BrandData('Hydro Flask', '32oz Wide', Icons.local_drink_rounded, Color(0xFF1565C0),
        'https://images.unsplash.com/photo-1536939459926-301728717817?w=400&q=80'),
    _BrandData('Stanley', 'Quencher 40oz', Icons.local_drink_rounded, Color(0xFF2E7D32),
        'https://images.unsplash.com/photo-1512273222628-4daea6e55abb?w=400&q=80'),
  ];
  if (t.contains('shoe') || t.contains('run')) return const [
    _BrandData('Nike', 'Air Max 270', Icons.directions_run_rounded, Color(0xFF111111),
        'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=400&q=80'),
    _BrandData('Adidas', 'Ultraboost 24', Icons.directions_run_rounded, Color(0xFF1C1C1C),
        'https://images.unsplash.com/photo-1593341646782-e0b495cff86d?w=400&q=80'),
    _BrandData('New Balance', 'Fresh Foam 1080', Icons.directions_run_rounded, Color(0xFFB71C1C),
        'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=400&q=80'),
  ];
  return null;
}

String? offerArtAsset(Offer o) => _brandsFor(o) != null ? '' : null;

class OfferArt extends StatefulWidget {
  final Offer offer;
  final double size;
  const OfferArt(this.offer, {super.key, required this.size});
  @override
  State<OfferArt> createState() => _OfferArtState();
}

class _OfferArtState extends State<OfferArt> {
  final _ctrl = PageController();
  int _page = 0;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.offer.imageUrl != null) {
      return ClipRRect(
        borderRadius:
            BorderRadius.circular(widget.size > 80 ? 14 : 8),
        child: Image.network(
          widget.offer.imageUrl!,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _slides(context),
        ),
      );
    }
    return _slides(context);
  }

  Widget _slides(BuildContext context) {
    final brands = _brandsFor(widget.offer);
    if (brands == null) return _GenericArt(size: widget.size);
    final r = BorderRadius.circular(widget.size > 80 ? 14 : 8);
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: ClipRRect(
        borderRadius: r,
        child: Stack(children: [
          PageView.builder(
            controller: _ctrl,
            itemCount: brands.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) =>
                _BrandSlide(data: brands[i], size: widget.size),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 8,
            child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (int i = 0; i < brands.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: i == _page ? 14 : 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: Colors.white
                            .withAlpha(i == _page ? 0xCC : 0x55),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ]),
          ),
        ]),
      ),
    );
  }
}

class _BrandSlide extends StatelessWidget {
  final _BrandData data;
  final double size;
  const _BrandSlide({required this.data, required this.size});

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    final labelSize = size < 100 ? 11.0 : 14.0;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(fit: StackFit.expand, children: [
        Image.network(data.imgUrl,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
                  color: data.color.withAlpha(0x18),
                  child: Center(
                      child: Icon(data.icon,
                          size: size * 0.28,
                          color: data.color.withAlpha(0xBB))),
                )),
        Positioned(
          left: 0, right: 0, bottom: 0, height: size * 0.55,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xCC000000)],
              ),
            ),
          ),
        ),
        Positioned(
          left: size * 0.07, right: size * 0.07, bottom: 24,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(data.brand,
                textAlign: TextAlign.center,
                maxLines: 1,
                style: TextStyle(
                    fontFamily: t.fontFamily,
                    fontSize: labelSize,
                    fontVariations: const [FontVariation('wght', 700)],
                    color: Colors.white)),
            Text(data.product,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontFamily: t.fontFamily,
                    fontSize: labelSize - 2,
                    color: Colors.white.withAlpha(0xBB))),
          ]),
        ),
      ]),
    );
  }
}

class _GenericArt extends StatelessWidget {
  final double size;
  const _GenericArt({required this.size});
  @override
  Widget build(BuildContext context) {
    const c = KaalColors.q2;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
          color: c.withAlpha(0x12),
          borderRadius: BorderRadius.circular(size > 80 ? 14 : 8)),
      child: Icon(Icons.card_giftcard_rounded,
          size: size * 0.35, color: c.withAlpha(0x99)),
    );
  }
}
