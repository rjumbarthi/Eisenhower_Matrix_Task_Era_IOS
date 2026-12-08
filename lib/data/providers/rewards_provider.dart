import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_provider.dart';

/// Rewards marketplace (Phase 8, migration 014). Read-only except
/// [redeemOffer], which calls the one server function that can spend RP.
/// The whole feature hides behind the `rewards` app flag.

class Offer {
  final String id, title, merchant, discount;
  final String? description;
  final int rpCost;
  final DateTime validTo;
  /// Free partner deal opened via a tracked link (migration 015); rpCost unused.
  final bool isAffiliate;
  const Offer({required this.id, required this.title, required this.merchant,
      required this.discount, this.description, required this.rpCost, required this.validTo,
      this.isAffiliate = false});
}

class Redemption {
  final String offerTitle, code;
  final int rpCost;
  final DateTime at;
  const Redemption({required this.offerTitle, required this.code, required this.rpCost, required this.at});
}

final offersProvider = FutureProvider<List<Offer>>((ref) async {
  ref.watch(authStateProvider);
  if (Supabase.instance.client.auth.currentUser == null) return const [];
  final rows = await Supabase.instance.client
      .from('offers')
      .select('id, title, description, discount_label, rp_cost, valid_to, affiliate_url, merchants(name)')
      .order('rp_cost');
  return [
    for (final r in rows)
      Offer(
        id: r['id'] as String,
        title: r['title'] as String,
        description: r['description'] as String?,
        merchant: (r['merchants'] as Map?)?['name'] as String? ?? '',
        discount: r['discount_label'] as String,
        rpCost: (r['rp_cost'] as num).toInt(),
        validTo: DateTime.parse(r['valid_to'] as String),
        isAffiliate: r['affiliate_url'] != null,
      ),
  ];
});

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

/// One key per redeem intent: reuse it when retrying the same tap so a
/// dropped response can never debit twice.
String newIdempotencyKey() {
  final r = Random.secure();
  return List.generate(24, (_) => r.nextInt(16).toRadixString(16)).join();
}

/// Server error codes raised by `redeem_offer` (migration 014).
const kRedeemErrors = {
  'rewards_disabled', 'account_too_new', 'offer_unavailable',
  'already_redeemed', 'insufficient_rp', 'sold_out',
};

/// Thrown by [redeemOffer]; [code] is one of [kRedeemErrors] or 'network'.
class RedeemFailure implements Exception {
  final String code;
  const RedeemFailure(this.code);
}

/// Spends RP on [offerId]; returns the voucher code.
Future<String> redeemOffer(String offerId, String idempotencyKey) async {
  try {
    final res = await Supabase.instance.client.rpc('redeem_offer',
        params: {'p_offer': offerId, 'p_idempotency_key': idempotencyKey});
    return (res as Map)['code'] as String;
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
