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
    final present = <String>{for (final o in (offers.valueOrNull ?? const [])) o.category}.toList();
    String catLabel(String id) => context.tr(cats[id]?.$1 ?? (id == 'other' ? 'Other' : id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KaalSubHeader(
          title: context.tr('Rewards'),
          subtitle: context.trf('{n} coins to spend', {'n': xp}),
          trailing: present.isNotEmpty
              ? _FiltersButton(
                  present: present, selected: _category,
                  catLabel: catLabel,
                  onSelect: (id) => setState(() => _category = id), t: t)
              : null,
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



                  // ── For your habits section ───────────────────────────
                  if (forYou.isNotEmpty && _category == null) ...[
                    _Caps(context.tr('FOR YOUR HABITS')),
                    _OfferGrid(
                      offers: forYou,
                      xp: xp,
                      locked: !isPro,
                      onOpen: (o) => _open(context, o, isPro, xp),
                    ),
                    const SizedBox(height: 4),
                    _Caps(context.tr('ALL REWARDS')),
                  ],

                  // ── Main offer grid ───────────────────────────────────
                  _OfferGrid(
                    offers: shown,
                    xp: xp,
                    locked: !isPro,
                    onOpen: (o) => _open(context, o, isPro, xp),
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
                      _OrderRow(order: o, onUpdated: _loadLocalData),
                  ],

                  // ── Leaderboard ───────────────────────────────────────
                  const SizedBox(height: 12),
                  const _Leaderboard(),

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

  void _open(BuildContext context, Offer o, bool isPro, num xp) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: const Color(0xB3000000),
        builder: (_) => o.isAffiliate
            ? _AffiliateSheet(offer: o)
            : _PlaceOrderSheet(
                offer: o,
                isPro: isPro,
                userCoins: xp.toInt(),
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
            child: _FilterChip(
              label: id == null ? context.tr('All') : catLabel(id),
              active: selected == id,
              t: t,
            ),
          ),
          const SizedBox(width: 6),
        ],
      ]),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool active;
  final KaalThemeData t;
  const _FilterChip({required this.label, required this.active, required this.t});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: active ? t.colors.accent.withAlpha(0x28) : t.colors.surf2,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: active ? t.colors.accent.withAlpha(0x80) : t.colors.bdr,
          width: active ? 1.0 : 0.5,
        ),
      ),
      child: Text(label,
          style: TextStyle(
            fontFamily: t.fontFamily,
            fontSize: 12,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? t.colors.accent : t.colors.ink2,
            height: 1,
          )),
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
  final bool isPro;
  final int userCoins;
  final VoidCallback onOrderPlaced;
  const _PlaceOrderSheet({
    required this.offer,
    required this.isPro,
    required this.userCoins,
    required this.onOrderPlaced,
  });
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
    _country.addListener(() { if (mounted) setState(() {}); });
  }

  static const _freeCountries = {
    'india', 'in', 'united states', 'us', 'usa', 'united kingdom', 'uk', 'gb',
    'canada', 'ca', 'australia', 'au', 'germany', 'de', 'france', 'fr',
    'singapore', 'sg', 'japan', 'jp', 'uae', 'ae', 'netherlands', 'nl',
  };
  String get _shippingStatus {
    final c = _country.text.trim().toLowerCase();
    if (c.isEmpty) return 'info';
    if (_freeCountries.any(c.contains)) return 'free';
    return 'paid';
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
    final canOrder = widget.isPro && widget.userCoins >= o.rpCost;
    final shortage = o.rpCost - widget.userCoins;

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
              color: canOrder ? c : t.colors.ink3),
          const SizedBox(width: 8),
          KaalPill(
              label: _shippingStatus == 'free'
                  ? context.tr('Free shipping')
                  : _shippingStatus == 'paid'
                      ? context.tr('+ Shipping fee')
                      : context.tr('Shipping: varies'),
              color: _shippingStatus == 'free'
                  ? t.colors.successFg
                  : _shippingStatus == 'paid'
                      ? const Color(0xFFE05C2A)
                      : t.colors.ink3),
        ]),
        const SizedBox(height: 4),
        Text(
          _shippingStatus == 'free'
              ? context.tr('Shipping covered by TaskEra for your region.')
              : _shippingStatus == 'paid'
                  ? context.tr('Additional shipping fee applies for your region.')
                  : context.tr('Enter your country to see shipping cost.'),
          style: t.type.label.copyWith(color: t.colors.ink3, height: 1.35),
        ),
        const SizedBox(height: 10),
        // ── Eligibility block ─────────────────────────────────────────
        if (!widget.isPro) ...[
          _EligibilityNote(
            icon: Icons.lock_rounded,
            text: context.tr('Pro plan required to place orders.'),
            color: t.colors.ink3,
            t: t,
          ),
          const SizedBox(height: 10),
          _Button(
            label: context.tr('Upgrade to Pro'),
            color: c,
            onTap: () => context.push(KaalRoutes.paywall),
          ),
        ] else if (!canOrder) ...[
          _EligibilityNote(
            icon: Icons.toll_rounded,
            text: context.trf(
                'You need {n} more coins to place this order.',
                {'n': shortage}),
            color: KaalColors.q1,
            t: t,
          ),
        ] else if (!_showForm) ...[
          _Button(
            label: context.tr('Place Order'),
            color: c,
            onTap: () => setState(() => _showForm = true),
          ),
        ],
        if (canOrder && _showForm) ...[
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
          const SizedBox(height: 10),
          // ── Final-sale disclaimer ─────────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: KaalColors.q1.withAlpha(0x0F),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(width: 0.5, color: KaalColors.q1.withAlpha(0x33)),
            ),
            child: Text(
              context.tr(
                  'All orders are final. No cancellations, exchanges, or refunds once confirmed.'),
              style: t.type.label.copyWith(
                  color: t.colors.textOrPlain(KaalColors.q1), height: 1.4),
            ),
          ),
          const SizedBox(height: 10),
          _Button(
            label: _busy
                ? context.tr('Placing order…')
                : context.trf('Confirm & deduct {n} coins', {'n': o.rpCost}),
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
        builder: (ctx) => GestureDetector(
          onTap: () => Navigator.pop(ctx),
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
  final VoidCallback onUpdated;
  const _OrderRow({required this.order, required this.onUpdated});

  void _edit(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditOrderSheet(order: order, onSaved: onUpdated),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    final date = order.createdAt;
    final orderNumber =
        '${date.year.toString().padLeft(4, '0')}'
        '${date.month.toString().padLeft(2, '0')}'
        '${date.day.toString().padLeft(2, '0')}'
        '#${order.id.toUpperCase()}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(order.offerTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.type.body.copyWith(color: t.colors.ink)),
            Text('Order number: $orderNumber',
                style: t.type.label.copyWith(color: t.colors.ink3)),
            Text(
              '${order.city}, ${order.country} · ${order.coinsCost} coins',
              style: t.type.label.copyWith(color: t.colors.ink3),
            ),
            const SizedBox(height: 2),
            if (order.trackingNumber != null)
              Text('Tracking: ${order.trackingNumber!}',
                  style: t.type.label.copyWith(color: t.colors.accent))
            else
              Text('Tracking info will be added once order is shipped.',
                  style: t.type.label.copyWith(color: t.colors.ink3)),
          ]),
        ),
        const SizedBox(width: 8),
        Column(mainAxisSize: MainAxisSize.min, children: [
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
          const SizedBox(height: 6),
          GestureDetector(
            onTap: () => _edit(context),
            child: Icon(Icons.edit_outlined, size: 16, color: t.colors.ink3),
          ),
        ]),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Edit order details + tracking sheet
// ─────────────────────────────────────────────────────────────────────────────

class _EditOrderSheet extends StatefulWidget {
  final MarketplaceOrder order;
  final VoidCallback onSaved;
  const _EditOrderSheet({required this.order, required this.onSaved});
  @override
  State<_EditOrderSheet> createState() => _EditOrderSheetState();
}

class _EditOrderSheetState extends State<_EditOrderSheet> {
  late final TextEditingController _name, _email, _addr1, _addr2,
      _city, _state, _country, _postal, _tracking;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final o = widget.order;
    _name     = TextEditingController(text: o.fullName);
    _email    = TextEditingController(text: o.email);
    _addr1    = TextEditingController(text: o.addressLine1);
    _addr2    = TextEditingController(text: o.addressLine2 ?? '');
    _city     = TextEditingController(text: o.city);
    _state    = TextEditingController(text: o.state);
    _country  = TextEditingController(text: o.country);
    _postal   = TextEditingController(text: o.postalCode);
    _tracking = TextEditingController(text: o.trackingNumber ?? '');
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _addr1, _addr2, _city, _state, _country, _postal, _tracking]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final updated = widget.order.copyWith(
      fullName: _name.text.trim(),
      email: _email.text.trim(),
      addressLine1: _addr1.text.trim(),
      addressLine2: _addr2.text.trim().isEmpty ? null : _addr2.text.trim(),
      city: _city.text.trim(),
      state: _state.text.trim(),
      country: _country.text.trim(),
      postalCode: _postal.text.trim(),
      trackingNumber: _tracking.text.trim().isEmpty ? null : _tracking.text.trim(),
    );
    await MarketplaceOrdersService.instance.updateOrder(updated);
    if (mounted) {
      Navigator.of(context).pop();
      widget.onSaved();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    final mq = MediaQuery.of(context);

    Widget field(String label, TextEditingController ctrl, {TextInputType? type}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: t.type.label.copyWith(color: t.colors.ink3)),
            const SizedBox(height: 4),
            TextField(
              controller: ctrl,
              keyboardType: type,
              style: t.type.body.copyWith(color: t.colors.ink),
              decoration: InputDecoration(
                filled: true,
                fillColor: t.colors.surf2,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: t.colors.bdr, width: 0.5),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: t.colors.bdr, width: 0.5),
                ),
              ),
            ),
          ]),
        );

    return KaalSheetSurface(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 20, 16, mq.viewInsets.bottom + 24),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Edit Order', style: t.type.topBarTitle.copyWith(color: t.colors.ink)),
            const SizedBox(height: 4),
            Text(widget.order.offerTitle,
                style: t.type.label.copyWith(color: t.colors.ink3)),
            const SizedBox(height: 16),
            Text('Tracking Number',
                style: t.type.label.copyWith(color: t.colors.accent, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            field('Tracking #', _tracking, type: TextInputType.text),
            const Divider(height: 20),
            Text('Shipping Details', style: t.type.label.copyWith(color: t.colors.ink3, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            field('Full name', _name),
            field('Email', _email, type: TextInputType.emailAddress),
            field('Address line 1', _addr1),
            field('Address line 2 (optional)', _addr2),
            field('City', _city),
            field('State / Province', _state),
            field('Country', _country),
            field('Postal code', _postal, type: TextInputType.number),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: _busy ? null : _save,
              child: Container(
                height: 44,
                decoration: BoxDecoration(
                  color: t.colors.accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    _busy ? 'Saving…' : 'Save',
                    style: t.type.body.copyWith(
                        color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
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

class _EligibilityNote extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final KaalThemeData t;
  const _EligibilityNote(
      {required this.icon, required this.text, required this.color, required this.t});

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text,
                style: t.type.label.copyWith(color: color, height: 1.4)),
          ),
        ],
      );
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

  if (t.contains('watch') || t.contains('smartwatch')) return const [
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

  if (t.contains('bottle') || t.contains('tumbler') || t.contains('flask')) return const [
    _BrandData('Yeti', 'Rambler 36oz', Icons.local_drink_rounded, Color(0xFFC41230),
        'https://images.unsplash.com/photo-1602143407151-7111542de6e8?w=400&q=80'),
    _BrandData('Hydro Flask', '32oz Wide', Icons.local_drink_rounded, Color(0xFF1565C0),
        'https://images.unsplash.com/photo-1536939459926-301728717817?w=400&q=80'),
    _BrandData('Stanley', 'Quencher 40oz', Icons.local_drink_rounded, Color(0xFF2E7D32),
        'https://images.unsplash.com/photo-1512273222628-4daea6e55abb?w=400&q=80'),
  ];

  if (t.contains('shoe') || t.contains('sneaker') || t.contains('run')) return const [
    _BrandData('Nike', 'Air Max 270', Icons.directions_run_rounded, Color(0xFF111111),
        'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=400&q=80'),
    _BrandData('Adidas', 'Ultraboost 24', Icons.directions_run_rounded, Color(0xFF1C1C1C),
        'https://images.unsplash.com/photo-1593341646782-e0b495cff86d?w=400&q=80'),
    _BrandData('New Balance', 'Fresh Foam 1080', Icons.directions_run_rounded, Color(0xFFB71C1C),
        'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=400&q=80'),
  ];

  if (t.contains('headphone') || t.contains('earbud') || t.contains('earphone') ||
      t.contains('airpod') || t.contains('earpiece')) return const [
    _BrandData('Apple', 'AirPods Pro 2', Icons.headphones_rounded, Color(0xFF1D1D1F),
        'https://images.unsplash.com/photo-1588423771073-b8903febb85b?w=400&q=80'),
    _BrandData('Sony', 'WH-1000XM5', Icons.headphones_rounded, Color(0xFF000000),
        'https://images.unsplash.com/photo-1546435770-a3e426bf472b?w=400&q=80'),
    _BrandData('Bose', 'QuietComfort 45', Icons.headphones_rounded, Color(0xFF1A237E),
        'https://images.unsplash.com/photo-1505740420928-5e560c06d30e?w=400&q=80'),
  ];

  if (t.contains('speaker') || t.contains('bluetooth') && t.contains('audio')) return const [
    _BrandData('JBL', 'Flip 6', Icons.speaker_rounded, Color(0xFFE53935),
        'https://images.unsplash.com/photo-1608043152269-423dbba4e7e1?w=400&q=80'),
    _BrandData('Bose', 'SoundLink Flex', Icons.speaker_rounded, Color(0xFF1A237E),
        'https://images.unsplash.com/photo-1608043152269-423dbba4e7e1?w=400&q=80'),
    _BrandData('UE', 'Boom 3', Icons.speaker_rounded, Color(0xFF880E4F),
        'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=400&q=80'),
  ];

  if (t.contains('gym') || t.contains('dumbbell') || t.contains('kettlebell') ||
      t.contains('weight') || t.contains('barbell')) return const [
    _BrandData('Rogue', 'Kettlebell 16kg', Icons.fitness_center_rounded, Color(0xFF212121),
        'https://images.unsplash.com/photo-1517963879433-6ad2b056d712?w=400&q=80'),
    _BrandData('Bowflex', 'SelectTech 552', Icons.fitness_center_rounded, Color(0xFFB71C1C),
        'https://images.unsplash.com/photo-1534438327276-14e5300c3a48?w=400&q=80'),
    _BrandData('CAP Barbell', 'Hex Dumbbell Set', Icons.fitness_center_rounded, Color(0xFF37474F),
        'https://images.unsplash.com/photo-1583454110551-21f2fa2afe61?w=400&q=80'),
  ];

  if (t.contains('backpack') || t.contains('bag') && !t.contains('gym')) return const [
    _BrandData('Fjällräven', 'Kånken 16L', Icons.backpack_rounded, Color(0xFF1565C0),
        'https://images.unsplash.com/photo-1491637639811-60e2756cc1c7?w=400&q=80'),
    _BrandData('Osprey', 'Daylite 13L', Icons.backpack_rounded, Color(0xFF2E7D32),
        'https://images.unsplash.com/photo-1553062407-98eeb64c6a62?w=400&q=80'),
    _BrandData('The North Face', 'Borealis 28L', Icons.backpack_rounded, Color(0xFF212121),
        'https://images.unsplash.com/photo-1622560480605-d83c853bc5c3?w=400&q=80'),
  ];

  if (t.contains('band') || t.contains('resistance') || t.contains('loop')) return const [
    _BrandData('TheraBand', 'Pro Resistance Set', Icons.sports_gymnastics_rounded, Color(0xFFE53935),
        'https://images.unsplash.com/photo-1598971639058-0e695d7ef6de?w=400&q=80'),
    _BrandData('Fit Simplify', 'Loop Bands 5-Pack', Icons.sports_gymnastics_rounded, Color(0xFF7B1FA2),
        'https://images.unsplash.com/photo-1517637382994-f02da38c6728?w=400&q=80'),
    _BrandData('WODFitters', 'Pull-Up Bands', Icons.sports_gymnastics_rounded, Color(0xFF00695C),
        'https://images.unsplash.com/photo-1598971639058-0e695d7ef6de?w=400&q=80'),
  ];

  if (t.contains('foam') || t.contains('roller') || t.contains('massage')) return const [
    _BrandData('TriggerPoint', 'GRID Foam Roller', Icons.sports_gymnastics_rounded, Color(0xFF1565C0),
        'https://images.unsplash.com/photo-1517517003900-7e2522892938?w=400&q=80'),
    _BrandData('Hyperice', 'Hypervolt Go 2', Icons.sports_gymnastics_rounded, Color(0xFF212121),
        'https://images.unsplash.com/photo-1619951090088-1770c3f6c16e?w=400&q=80'),
    _BrandData('RumbleRoller', 'Full-Size 31"', Icons.sports_gymnastics_rounded, Color(0xFF880E4F),
        'https://images.unsplash.com/photo-1517517003900-7e2522892938?w=400&q=80'),
  ];

  if (t.contains('protein') || t.contains('supplement') || t.contains('whey') ||
      t.contains('creatine') || t.contains('preworkout') || t.contains('pre-workout')) return const [
    _BrandData('Optimum Nutrition', 'Gold Standard Whey', Icons.local_pharmacy_rounded, Color(0xFF1565C0),
        'https://images.unsplash.com/photo-1593095948071-474c5cc2989d?w=400&q=80'),
    _BrandData('Myprotein', 'Impact Whey 2.5kg', Icons.local_pharmacy_rounded, Color(0xFFE53935),
        'https://images.unsplash.com/photo-1610614991563-0f7b39b7ff2d?w=400&q=80'),
    _BrandData('Garden of Life', 'Sport Organic', Icons.local_pharmacy_rounded, Color(0xFF2E7D32),
        'https://images.unsplash.com/photo-1593095948071-474c5cc2989d?w=400&q=80'),
  ];

  if (t.contains('journal') || t.contains('planner') || t.contains('notebook') ||
      t.contains('book') && !t.contains('audio')) return const [
    _BrandData('Moleskine', 'Classic Notebook', Icons.menu_book_rounded, Color(0xFF1A1A1A),
        'https://images.unsplash.com/photo-1517842645767-c639042777db?w=400&q=80'),
    _BrandData('Leuchtturm1917', 'Hardcover A5', Icons.menu_book_rounded, Color(0xFF1565C0),
        'https://images.unsplash.com/photo-1455390582262-044cdead277a?w=400&q=80'),
    _BrandData('Rocketbook', 'Fusion Smart', Icons.menu_book_rounded, Color(0xFF7B1FA2),
        'https://images.unsplash.com/photo-1512820790803-83ca734da794?w=400&q=80'),
  ];

  if (t.contains('shirt') || t.contains('apparel') || t.contains('clothing') ||
      t.contains('tee') || t.contains('hoodie') || t.contains('jacket')) return const [
    _BrandData('Nike', 'Dri-FIT Training', Icons.checkroom_rounded, Color(0xFF111111),
        'https://images.unsplash.com/photo-1521572163474-6864f9cf17ab?w=400&q=80'),
    _BrandData('Under Armour', 'HeatGear Tee', Icons.checkroom_rounded, Color(0xFF1565C0),
        'https://images.unsplash.com/photo-1593404912232-5b5e30d7dcf4?w=400&q=80'),
    _BrandData('Lululemon', 'Metal Vent Tee', Icons.checkroom_rounded, Color(0xFF1A1A1A),
        'https://images.unsplash.com/photo-1562183241-840b8af0721e?w=400&q=80'),
  ];

  if (t.contains('sunglass') || t.contains('glass') || t.contains('eyewear')) return const [
    _BrandData('Oakley', 'Holbrook XL', Icons.wb_sunny_rounded, Color(0xFF880E4F),
        'https://images.unsplash.com/photo-1572635196237-14b3f281503f?w=400&q=80'),
    _BrandData('Ray-Ban', 'Wayfarer Classic', Icons.wb_sunny_rounded, Color(0xFF1A1A1A),
        'https://images.unsplash.com/photo-1511499767150-a48a237f0083?w=400&q=80'),
    _BrandData('Maui Jim', 'Punchbowl', Icons.wb_sunny_rounded, Color(0xFF01579B),
        'https://images.unsplash.com/photo-1508296695146-257a814070b4?w=400&q=80'),
  ];

  if (t.contains('tracker') || t.contains('fitbit') || t.contains('band') && t.contains('fit')) return const [
    _BrandData('Fitbit', 'Charge 6', Icons.monitor_heart_rounded, Color(0xFF01579B),
        'https://images.unsplash.com/photo-1575311373937-040b8e1fd5b6?w=400&q=80'),
    _BrandData('Garmin', 'Vivosmart 5', Icons.monitor_heart_rounded, Color(0xFF007DC3),
        'https://images.unsplash.com/photo-1575311373937-040b8e1fd5b6?w=400&q=80'),
    _BrandData('Whoop', 'Strap 4.0', Icons.monitor_heart_rounded, Color(0xFF212121),
        'https://images.unsplash.com/photo-1575311373937-040b8e1fd5b6?w=400&q=80'),
  ];

  if (t.contains('jump') || t.contains('rope') || t.contains('skip')) return const [
    _BrandData('CrossRope', 'Get Lean Set', Icons.sports_gymnastics_rounded, Color(0xFFE53935),
        'https://images.unsplash.com/photo-1534258936925-c58bed479fcb?w=400&q=80'),
    _BrandData('Rogue', 'SR-1 Speed Rope', Icons.sports_gymnastics_rounded, Color(0xFF212121),
        'https://images.unsplash.com/photo-1534258936925-c58bed479fcb?w=400&q=80'),
    _BrandData('WOD Nation', 'Speed Jump Rope', Icons.sports_gymnastics_rounded, Color(0xFF1565C0),
        'https://images.unsplash.com/photo-1534258936925-c58bed479fcb?w=400&q=80'),
  ];

  if (t.contains('bike') || t.contains('cycle') || t.contains('cycling')) return const [
    _BrandData('Peloton', 'Bike+ Bundle', Icons.directions_bike_rounded, Color(0xFF000000),
        'https://images.unsplash.com/photo-1534438327276-14e5300c3a48?w=400&q=80'),
    _BrandData('Trek', 'FX Sport 4', Icons.directions_bike_rounded, Color(0xFFB71C1C),
        'https://images.unsplash.com/photo-1476612574061-edd1a40ac8b5?w=400&q=80'),
    _BrandData('Specialized', 'Sirrus X 3.0', Icons.directions_bike_rounded, Color(0xFFE53935),
        'https://images.unsplash.com/photo-1507035895480-2b3156c31fc8?w=400&q=80'),
  ];

  if (t.contains('mat') && !t.contains('yoga')) return const [
    _BrandData('Lululemon', 'Reversible Mat 5mm', Icons.self_improvement_rounded, Color(0xFF1A1A1A),
        'https://images.unsplash.com/photo-1601925228884-ce4e01b02e01?w=400&q=80'),
    _BrandData('Liforme', 'Original Mat', Icons.self_improvement_rounded, Color(0xFF2E7D32),
        'https://images.unsplash.com/photo-1544367567-0f2fcb009e0b?w=400&q=80'),
    _BrandData('Jade Yoga', 'Harmony Mat', Icons.self_improvement_rounded, Color(0xFF33691E),
        'https://images.unsplash.com/photo-1483721310020-03333e577078?w=400&q=80'),
  ];

  if (t.contains('gift') || t.contains('voucher') || t.contains('gift card') ||
      t.contains('credit')) return const [
    _BrandData('Amazon', 'Gift Card', Icons.card_giftcard_rounded, Color(0xFFFF9900),
        'https://images.unsplash.com/photo-1549465220-1a8b9238cd48?w=400&q=80'),
    _BrandData('Flipkart', 'Gift Card', Icons.card_giftcard_rounded, Color(0xFF047BD5),
        'https://images.unsplash.com/photo-1612103198005-b238154f4590?w=400&q=80'),
    _BrandData('TaskEra', 'Store Credit', Icons.card_giftcard_rounded, Color(0xFF6C47FF),
        'https://images.unsplash.com/photo-1549465220-1a8b9238cd48?w=400&q=80'),
  ];

  // ── Category-level fallback ────────────────────────────────────────────
  final cat = o.category.toLowerCase();

  if (cat.contains('health') || cat.contains('wellness') || cat.contains('medical')) return const [
    _BrandData('Fitbit', 'Health Tracker', Icons.monitor_heart_rounded, Color(0xFF01579B),
        'https://images.unsplash.com/photo-1575311373937-040b8e1fd5b6?w=400&q=80'),
    _BrandData('Withings', 'ScanWatch 2', Icons.monitor_heart_rounded, Color(0xFF1A1A1A),
        'https://images.unsplash.com/photo-1559757148-5c350d0d3c56?w=400&q=80'),
    _BrandData('Oura', 'Ring Gen 3', Icons.monitor_heart_rounded, Color(0xFF363636),
        'https://images.unsplash.com/photo-1616348436168-de43ad0db179?w=400&q=80'),
  ];

  if (cat.contains('fitness') || cat.contains('sport') || cat.contains('exercise')) return const [
    _BrandData('Nike', 'Training Gear', Icons.fitness_center_rounded, Color(0xFF111111),
        'https://images.unsplash.com/photo-1517963879433-6ad2b056d712?w=400&q=80'),
    _BrandData('Under Armour', 'UA Rush Set', Icons.fitness_center_rounded, Color(0xFF1565C0),
        'https://images.unsplash.com/photo-1534438327276-14e5300c3a48?w=400&q=80'),
    _BrandData('Rogue', 'Fitness Bundle', Icons.fitness_center_rounded, Color(0xFF212121),
        'https://images.unsplash.com/photo-1583454110551-21f2fa2afe61?w=400&q=80'),
  ];

  if (cat.contains('tech') || cat.contains('gadget') || cat.contains('electronic')) return const [
    _BrandData('Apple', 'AirPods Pro 2', Icons.headphones_rounded, Color(0xFF1D1D1F),
        'https://images.unsplash.com/photo-1588423771073-b8903febb85b?w=400&q=80'),
    _BrandData('Samsung', 'Galaxy Buds3', Icons.headphones_rounded, Color(0xFF1428A0),
        'https://images.unsplash.com/photo-1546435770-a3e426bf472b?w=400&q=80'),
    _BrandData('Sony', 'WH-1000XM5', Icons.headphones_rounded, Color(0xFF000000),
        'https://images.unsplash.com/photo-1505740420928-5e560c06d30e?w=400&q=80'),
  ];

  if (cat.contains('food') || cat.contains('nutrition') || cat.contains('meal') ||
      cat.contains('drink') || cat.contains('coffee')) return const [
    _BrandData('Blue Apron', 'Meal Kit 4-serving', Icons.restaurant_rounded, Color(0xFF1565C0),
        'https://images.unsplash.com/photo-1543362906-acfc16c67564?w=400&q=80'),
    _BrandData('Nespresso', 'Vertuo Pop', Icons.local_cafe_rounded, Color(0xFF1A1A1A),
        'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?w=400&q=80'),
    _BrandData('AG1', '30-day Supply', Icons.local_pharmacy_rounded, Color(0xFF2E7D32),
        'https://images.unsplash.com/photo-1544145945-f90425340c7e?w=400&q=80'),
  ];

  if (cat.contains('home') || cat.contains('lifestyle') || cat.contains('living')) return const [
    _BrandData('Dyson', 'Air Purifier', Icons.air_rounded, Color(0xFF880E4F),
        'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=400&q=80'),
    _BrandData('Philips Hue', 'Starter Kit', Icons.lightbulb_rounded, Color(0xFF1565C0),
        'https://images.unsplash.com/photo-1558618666-fcd25c85cd64?w=400&q=80'),
    _BrandData('Echelon', 'Smart Bike', Icons.pedal_bike_rounded, Color(0xFFE53935),
        'https://images.unsplash.com/photo-1476612574061-edd1a40ac8b5?w=400&q=80'),
  ];

  if (cat.contains('apparel') || cat.contains('fashion') || cat.contains('clothing') ||
      cat.contains('wear')) return const [
    _BrandData('Lululemon', 'ABC Pants', Icons.checkroom_rounded, Color(0xFF1A1A1A),
        'https://images.unsplash.com/photo-1562183241-840b8af0721e?w=400&q=80'),
    _BrandData('Nike', 'Dri-FIT Set', Icons.checkroom_rounded, Color(0xFF111111),
        'https://images.unsplash.com/photo-1521572163474-6864f9cf17ab?w=400&q=80'),
    _BrandData('Adidas', 'Ultraboost 24', Icons.checkroom_rounded, Color(0xFF1C1C1C),
        'https://images.unsplash.com/photo-1593341646782-e0b495cff86d?w=400&q=80'),
  ];

  if (cat.contains('travel') || cat.contains('outdoor') || cat.contains('adventure')) return const [
    _BrandData('Patagonia', 'Nano Puff Jacket', Icons.hiking_rounded, Color(0xFF1565C0),
        'https://images.unsplash.com/photo-1622560480605-d83c853bc5c3?w=400&q=80'),
    _BrandData('Osprey', 'Farpoint 40L', Icons.backpack_rounded, Color(0xFF2E7D32),
        'https://images.unsplash.com/photo-1553062407-98eeb64c6a62?w=400&q=80'),
    _BrandData('Allbirds', 'Tree Runner', Icons.directions_run_rounded, Color(0xFF33691E),
        'https://images.unsplash.com/photo-1491553895911-0055eca6402d?w=400&q=80'),
  ];

  if (cat.contains('productivity') || cat.contains('education') || cat.contains('learn')) return const [
    _BrandData('Moleskine', 'Smart Notebook', Icons.menu_book_rounded, Color(0xFF1A1A1A),
        'https://images.unsplash.com/photo-1517842645767-c639042777db?w=400&q=80'),
    _BrandData('Rocketbook', 'Fusion Planner', Icons.menu_book_rounded, Color(0xFF7B1FA2),
        'https://images.unsplash.com/photo-1512820790803-83ca734da794?w=400&q=80'),
    _BrandData('Kindle', 'Paperwhite', Icons.menu_book_rounded, Color(0xFF1565C0),
        'https://images.unsplash.com/photo-1523275335684-37898b6baf30?w=400&q=80'),
  ];

  // ── Absolute catch-all: wellness lifestyle photos so nothing shows a placeholder ──
  return const [
    _BrandData('Active Living', 'Wellness Pack', Icons.spa_rounded, Color(0xFF2E7D32),
        'https://images.unsplash.com/photo-1544367567-0f2fcb009e0b?w=400&q=80'),
    _BrandData('Premium Gear', 'Lifestyle Set', Icons.card_giftcard_rounded, Color(0xFF6C47FF),
        'https://images.unsplash.com/photo-1549465220-1a8b9238cd48?w=400&q=80'),
    _BrandData('Performance', 'Pro Bundle', Icons.fitness_center_rounded, Color(0xFF880E4F),
        'https://images.unsplash.com/photo-1517963879433-6ad2b056d712?w=400&q=80'),
  ];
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

// ─────────────────────────────────────────────────────────────────────────────
// Filters button (top-right of header) + filter bottom sheet
// ─────────────────────────────────────────────────────────────────────────────

class _FiltersButton extends StatelessWidget {
  final List<String> present;
  final String? selected;
  final String Function(String) catLabel;
  final void Function(String?) onSelect;
  final KaalThemeData t;
  const _FiltersButton(
      {required this.present, this.selected, required this.catLabel,
       required this.onSelect, required this.t});

  @override
  Widget build(BuildContext context) {
    final active = selected != null;
    final c = active ? t.colors.accent : t.colors.ink3;
    return GestureDetector(
      onTap: () => showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (_) => KaalSheetSurface(
          child: _FilterSheet(
            present: present, selected: selected,
            catLabel: catLabel, onSelect: onSelect, t: t),
        ),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(width: 0.5, color: active ? t.colors.accent : t.colors.bdr),
          color: active ? t.colors.accent.withAlpha(0x18) : Colors.transparent,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.tune_rounded, size: 14, color: c),
          const SizedBox(width: 4),
          Text(active ? catLabel(selected!) : context.tr('Filters'),
              style: TextStyle(
                fontFamily: t.fontFamily, fontSize: 12,
                fontVariations: const [FontVariation('wght', 600)], color: c)),
        ]),
      ),
    );
  }
}

class _FilterSheet extends StatelessWidget {
  final List<String> present;
  final String? selected;
  final String Function(String) catLabel;
  final void Function(String?) onSelect;
  final KaalThemeData t;
  const _FilterSheet(
      {required this.present, this.selected, required this.catLabel,
       required this.onSelect, required this.t});

  Widget _row(BuildContext context, String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        child: Row(children: [
          Expanded(child: Text(label,
              style: t.type.body.copyWith(color: active ? t.colors.accent : t.colors.ink))),
          if (active) Icon(Icons.check_rounded, size: 18, color: t.colors.accent),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: t.colors.appBg.withValues(alpha: 0.92),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        border: Border(top: BorderSide(width: 0.5, color: t.colors.bdr)),
      ),
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(width: 36, height: 4,
              decoration: BoxDecoration(
                  color: t.colors.ink3.withAlpha(0x40),
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(context.tr('Filter by Category'),
                style: t.type.body.copyWith(
                    fontVariations: const [FontVariation('wght', 700)],
                    color: t.colors.ink)),
          ),
          const SizedBox(height: 4),
          _row(context, context.tr('All'), selected == null, () {
            onSelect(null);
            Navigator.pop(context);
          }),
          for (final id in present)
            _row(context, catLabel(id), selected == id, () {
              onSelect(id);
              Navigator.pop(context);
            }),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Community leaderboard (10 fake users, local only)
// ─────────────────────────────────────────────────────────────────────────────

class _Leaderboard extends StatelessWidget {
  const _Leaderboard();

  static const _users = [
    ('Arjun S.', 1840, '🏆'),
    ('Priya M.', 1720, '🥈'),
    ('Carlos R.', 1680, '🥉'),
    ('Nadia K.', 1540, ''),
    ('James T.', 1490, ''),
    ('Yuki H.', 1420, ''),
    ('Fatima A.', 1380, ''),
    ('Marcus L.', 1310, ''),
    ('Elena B.', 1270, ''),
    ('Ravi N.', 1220, ''),
  ];

  @override
  Widget build(BuildContext context) {
    final t = KaalTheme.of(context);
    return CardSection(
      title: context.tr('COIN EARNERS THIS MONTH'),
      children: [
        for (var i = 0; i < _users.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: Row(children: [
              Container(
                width: 28, height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < 3
                      ? KaalColors.q1.withAlpha(0x20)
                      : t.colors.surf2.withAlpha(0x40),
                ),
                child: Text(
                  _users[i].$3.isNotEmpty ? _users[i].$3 : '${i + 1}',
                  style: TextStyle(
                      fontFamily: t.fontFamily,
                      fontSize: _users[i].$3.isNotEmpty ? 14 : 11,
                      fontVariations: const [FontVariation('wght', 700)],
                      color: i < 3 ? KaalColors.q1 : t.colors.ink3),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(_users[i].$1,
                  style: t.type.body.copyWith(color: t.colors.ink))),
              Text('${_users[i].$2} coins',
                  style: t.type.label.copyWith(
                      color: t.colors.ink3,
                      fontVariations: const [FontVariation('wght', 600)])),
            ]),
          ),
      ],
    );
  }
}
