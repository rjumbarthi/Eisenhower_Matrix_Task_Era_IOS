import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/rewards/challenges.dart';
import 'auth_provider.dart';
import 'habits_provider.dart';

/// Rewards marketplace (Phase 8, migration 014). Read-only except
/// [redeemOffer], which calls the one server function that can spend RP.
/// The whole feature hides behind the `rewards` app flag.

/// English label key for an offer type (018), shown on cards and posts.
String offerTypeLabel(String? type) => const {
      'discount': 'Discount', 'affiliate': 'Partner deal', 'sponsored': 'Sponsored',
      'funded_claim': 'Funded claim', 'user_paid': 'Paid offer',
    }[type] ?? 'Discount';

class Offer {
  final String id, title, merchant, discount;
  final String? description;
  final int rpCost;
  final DateTime validTo;
  /// Free partner deal opened via a tracked link (migration 015); rpCost unused.
  final bool isAffiliate;
  /// Listing fields from migration 018; defaults keep pre-018 rows working.
  final String type, category, fundingSource;
  final String? imageUrl, currency, terms, instructions, disclosure;
  final double? retailPrice, userPrice;
  final List<String> regions;
  const Offer({required this.id, required this.title, required this.merchant,
      required this.discount, this.description, required this.rpCost, required this.validTo,
      this.isAffiliate = false, String? type, this.category = 'other', this.fundingSource = 'merchant',
      this.imageUrl, this.currency, this.terms, this.instructions, this.disclosure,
      this.retailPrice, this.userPrice, this.regions = const []})
      : type = type ?? (isAffiliate ? 'affiliate' : 'discount');

  /// "Free" only for a funded claim that costs the user nothing. A discount
  /// is never free, whatever its price fields say.
  bool get isFree => type == 'funded_claim' && userPrice == 0;

  /// English label key for the offer type, shown on every card.
  String get typeLabel => offerTypeLabel(type);

  factory Offer.fromRow(Map<String, dynamic> r) {
    double? num_(Object? v) => v == null ? null : (v as num).toDouble();
    return Offer(
      id: r['id'] as String,
      title: r['title'] as String,
      description: r['description'] as String?,
      merchant: (r['merchants'] as Map?)?['name'] as String? ?? '',
      discount: r['discount_label'] as String,
      rpCost: (r['rp_cost'] as num).toInt(),
      validTo: DateTime.parse(r['valid_to'] as String),
      isAffiliate: r['is_affiliate'] == true,
      type: r['offer_type'] as String?,
      category: r['category'] as String? ?? 'other',
      fundingSource: r['funding_source'] as String? ?? 'merchant',
      imageUrl: r['image_url'] as String?,
      currency: r['currency'] as String?,
      terms: r['terms'] as String?,
      instructions: r['instructions'] as String?,
      disclosure: r['disclosure'] as String?,
      retailPrice: num_(r['retail_price']),
      userPrice: num_(r['user_price']),
      regions: [for (final x in (r['regions'] as List? ?? const [])) x as String],
    );
  }
}

/// "INR 1,299" style, no locale package needed. Null when there's no price.
String? formatPrice(double? v, String? currency) {
  if (v == null || currency == null) return null;
  final s = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  return '$currency $s';
}

class Redemption {
  final String offerTitle, code;
  final int rpCost;
  final DateTime at;
  const Redemption({required this.offerTitle, required this.code, required this.rpCost, required this.at});
}

final offersProvider = FutureProvider<List<Offer>>((ref) async {
  ref.watch(authStateProvider);
  final local = _localBookOffers();
  if (Supabase.instance.client.auth.currentUser == null) return local;
  final rows = await Supabase.instance.client
      .from('offers')
      // Named columns: affiliate_url is server-only since 031 ('*' is refused).
      .select('id, title, description, discount_label, rp_cost, valid_to, is_affiliate, offer_type, '
          'category, funding_source, image_url, currency, terms, instructions, disclosure, '
          'retail_price, user_price, regions, merchants(name)')
      .order('rp_cost');
  return [...[for (final r in rows) Offer.fromRow(r)], ...local];
});

List<Offer> _localBookOffers() => const [
  Offer(id: 'local_alchemist', title: 'The Alchemist', merchant: 'Books for Achievers',
      discount: 'Free book', rpCost: 150, validTo: DateTime(2029, 12, 31),
      type: 'funded_claim', category: 'productivity', userPrice: 0,
      description: 'Paulo Coelho — follow your personal legend.',
      imageUrl: 'https://images.unsplash.com/photo-1544947950-fa07a98d237f?w=400&q=80'),
  Offer(id: 'local_atomic_habits', title: 'Atomic Habits', merchant: 'Books for Achievers',
      discount: 'Free book', rpCost: 200, validTo: DateTime(2029, 12, 31),
      type: 'funded_claim', category: 'productivity', userPrice: 0,
      description: 'James Clear — tiny changes, remarkable results.',
      imageUrl: 'https://images.unsplash.com/photo-1512820790803-83ca734da794?w=400&q=80'),
  Offer(id: 'local_deep_work', title: 'Deep Work', merchant: 'Books for Achievers',
      discount: 'Free book', rpCost: 180, validTo: DateTime(2029, 12, 31),
      type: 'funded_claim', category: 'productivity', userPrice: 0,
      description: 'Cal Newport — rules for focused success.',
      imageUrl: 'https://images.unsplash.com/photo-1517842645767-c639042777db?w=400&q=80'),
  Offer(id: 'local_essentialism', title: 'Essentialism', merchant: 'Books for Achievers',
      discount: 'Free book', rpCost: 175, validTo: DateTime(2029, 12, 31),
      type: 'funded_claim', category: 'productivity', userPrice: 0,
      description: 'Greg McKeown — the disciplined pursuit of less.',
      imageUrl: 'https://images.unsplash.com/photo-1495446815901-a7297e633e8d?w=400&q=80'),
  Offer(id: 'local_7habits', title: 'The 7 Habits', merchant: 'Books for Achievers',
      discount: 'Free book', rpCost: 220, validTo: DateTime(2029, 12, 31),
      type: 'funded_claim', category: 'productivity', userPrice: 0,
      description: 'Stephen Covey — be highly effective.',
      imageUrl: 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=400&q=80'),
];

/// Offer category id → (label, habit category ids). Empty before migration 018.
final offerCategoriesProvider = FutureProvider<Map<String, (String, List<String>)>>((ref) async {
  ref.watch(authStateProvider);
  if (Supabase.instance.client.auth.currentUser == null) return const {};
  try {
    final rows = await Supabase.instance.client
        .from('offer_categories').select('id, label, habit_categories').order('sort');
    return {
      for (final r in rows)
        r['id'] as String: (r['label'] as String, [for (final h in r['habit_categories'] as List) h as String]),
    };
  } on PostgrestException {
    return const {};
  }
});

/// Habit category ids the user actually tracks, for "For your habits".
final myHabitCategoriesProvider = Provider<Set<String>>((ref) => {
      for (final h in ref.watch(habitsProvider).valueOrNull ?? const []) h.category ?? 'other',
    });

/// Most RP a week of challenges can pay (fitness + tasks top tiers) — the
/// "within a week of affording" horizon for recommendations.
final int kMaxWeeklyRp =
    kChallenges.where((c) => c.days == 7).fold(0, (s, c) => s + c.maxPoints);

/// Offers matching the user's habits that they can afford now or within a week.
List<Offer> offersForHabits(List<Offer> offers, Map<String, (String, List<String>)> cats,
    Set<String> habitCats, int rp) => [
      for (final o in offers)
        if (!o.isAffiliate && o.rpCost - rp <= kMaxWeeklyRp
            && (cats[o.category]?.$2 ?? const []).any(habitCats.contains)) o,
    ];

final myRedemptionsProvider = FutureProvider<List<Redemption>>((ref) async {
  ref.watch(authStateProvider);
  if (Supabase.instance.client.auth.currentUser == null) return const [];
  final rows = await Supabase.instance.client
      .from('redemptions')
      .select('code, rp_cost, created_at, offers(title)')
      .order('created_at', ascending: false);
  return [
    for (final r in rows)
      Redemption(
        offerTitle: (r['offers'] as Map?)?['title'] as String? ?? '',
        code: r['code'] as String,
        rpCost: (r['rp_cost'] as num).toInt(),
        at: DateTime.parse(r['created_at'] as String),
      ),
  ];
});

/// One row of the RP ledger (migration 012): +milestone or −redemption.
class RpEntry {
  /// Ledger row id; null in tests. Needed to share a challenge (020).
  final int? id;
  final int delta;
  final String reason;
  final String? ruleId;
  final DateTime at;
  /// Server explanation, e.g. {challenge, period_start, units, tier} (017).
  final Map<String, dynamic> details;
  const RpEntry({this.id, required this.delta, required this.reason, this.ruleId, required this.at,
      this.details = const {}});

  /// Streak length from rule ids like `streak_30`; null for other reasons.
  int? get streakDays => ruleId != null && ruleId!.startsWith('streak_')
      ? int.tryParse(ruleId!.substring(7)) : null;
}

/// Latest 50 RP movements, newest first. rp_ledger is SELECT-granted to the
/// owner only (RLS), so this never sees another user's rows.
final rpHistoryProvider = FutureProvider<List<RpEntry>>((ref) async {
  ref.watch(authStateProvider);
  if (Supabase.instance.client.auth.currentUser == null) return const [];
  final rows = await Supabase.instance.client
      .from('rp_ledger')
      .select('id, delta, reason, rule_id, details, created_at')
      .neq('reason', 'converted') // 025: the one-off RP→XP move, already in XP
      .order('created_at', ascending: false)
      .limit(50);
  return [
    for (final r in rows)
      RpEntry(
        id: (r['id'] as num).toInt(),
        delta: (r['delta'] as num).toInt(),
        reason: r['reason'] as String,
        ruleId: r['rule_id'] as String?,
        at: DateTime.parse(r['created_at'] as String).toLocal(),
        details: (r['details'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
  ];
});

/// Qualifying actions of the last 60 days (rp_units, migration 017), for
/// challenge progress. Null when signed out: RP is server-only.
final rpUnitsProvider = FutureProvider.autoDispose<List<RpUnit>?>((ref) async {
  ref.watch(authStateProvider);
  if (Supabase.instance.client.auth.currentUser == null) return null;
  final since = DateTime.now().subtract(const Duration(days: 60));
  final rows = await Supabase.instance.client
      .from('rp_units')
      .select('challenge, day')
      .gte('day', '${since.year}-${since.month.toString().padLeft(2, '0')}-${since.day.toString().padLeft(2, '0')}');
  return [for (final r in rows) RpUnit(r['challenge'] as String, DateTime.parse(r['day'] as String))];
});

/// One key per redeem intent: reuse it when retrying the same tap so a
/// dropped response can never debit twice.
String newIdempotencyKey() {
  final r = Random.secure();
  return List.generate(24, (_) => r.nextInt(16).toRadixString(16)).join();
}

/// Server error codes raised by `redeem_offer` (migration 014).
const kRedeemErrors = {
  'rewards_disabled', 'account_too_new', 'offer_unavailable',
  'already_redeemed', 'insufficient_rp', 'insufficient_xp', 'sold_out', // 023: store is paid in XP
  'pro_required', // 024: claiming needs Pro
  'region_unavailable', 'not_eligible', // migration 018
  'rate_limited', // migration 019 (open_affiliate_offer)
};

/// Thrown by [redeemOffer]; [code] is one of [kRedeemErrors] or 'network'.
class RedeemFailure implements Exception {
  final String code;
  const RedeemFailure(this.code);
}

/// Spends RP on [offerId]; returns the voucher code and the redemption id
/// (for sharing to the community).
/// [region] (ISO country) is only sent when the offer is region-limited, so
/// this keeps working against the two-argument pre-018 function.
Future<({String code, String? redemptionId})> redeemOffer(String offerId, String idempotencyKey, {String? region}) async {
  try {
    final res = await Supabase.instance.client.rpc('redeem_offer', params: {
      'p_offer': offerId, 'p_idempotency_key': idempotencyKey,
      if (region != null) 'p_region': region,
    });
    final m = res as Map;
    return (code: m['code'] as String, redemptionId: m['redemption_id'] as String?);
  } on PostgrestException catch (e) {
    throw RedeemFailure(kRedeemErrors.contains(e.message) ? e.message : 'network');
  } catch (_) {
    throw const RedeemFailure('network');
  }
}

/// Logs the click server-side and returns the partner link tagged with the
/// click id (`subid`) for attribution. Throws [RedeemFailure] like [redeemOffer].
Future<String> openAffiliateOffer(String offerId) async {
  try {
    return await Supabase.instance.client
        .rpc('open_affiliate_offer', params: {'p_offer': offerId}) as String;
  } on PostgrestException catch (e) {
    throw RedeemFailure(kRedeemErrors.contains(e.message) ? e.message : 'network');
  } catch (_) {
    throw const RedeemFailure('network');
  }
}
