import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_provider.dart';

/// Community feed (migration 020). Read-only view + server functions: the app
/// never writes a post itself, it asks the server to share one of the user's
/// own redemptions or challenge rewards. Hidden behind the `community` flag.

class CommunityPost {
  final String id, kind, pseudonym;
  final DateTime at;
  final bool isMine;
  // kind == 'challenge'
  final String? challenge;
  final int? units, rpEarned;
  // kind == 'claim'
  final String? offerType, offerTitle, merchantName, disclosure, claimStatus;
  final int? rpCost;

  const CommunityPost({required this.id, required this.kind, required this.pseudonym, required this.at,
      this.isMine = false, this.challenge, this.units, this.rpEarned, this.offerType, this.offerTitle,
      this.merchantName, this.disclosure, this.claimStatus, this.rpCost});

  factory CommunityPost.fromRow(Map<String, dynamic> r) => CommunityPost(
        id: r['id'] as String,
        kind: r['kind'] as String,
        pseudonym: r['pseudonym'] as String,
        at: DateTime.parse(r['created_at'] as String).toLocal(),
        isMine: r['is_mine'] == true,
        challenge: r['challenge'] as String?,
        units: (r['units'] as num?)?.toInt(),
        rpEarned: (r['rp_earned'] as num?)?.toInt(),
        offerType: r['offer_type'] as String?,
        offerTitle: r['offer_title'] as String?,
        merchantName: r['merchant_name'] as String?,
        disclosure: r['disclosure'] as String?,
        claimStatus: r['claim_status'] as String?,
        rpCost: (r['rp_cost'] as num?)?.toInt(),
      );
}

/// Latest 50 visible posts; null when signed out. Empty before 020 exists or
/// while the flag is off (the view returns nothing then).
final communityFeedProvider = FutureProvider.autoDispose<List<CommunityPost>?>((ref) async {
  ref.watch(authStateProvider);
  if (Supabase.instance.client.auth.currentUser == null) return null;
  try {
    final rows = await Supabase.instance.client
        .from('community_feed')
        .select()
        .order('created_at', ascending: false)
        .limit(50);
    return [for (final r in rows) CommunityPost.fromRow(r)];
  } on PostgrestException {
    return const [];
  }
});

/// The user's pseudonym, generated on first ask. Null when signed out or
/// before 020 exists.
final myPseudonymProvider = FutureProvider.autoDispose<String?>((ref) async {
  ref.watch(authStateProvider);
  if (Supabase.instance.client.auth.currentUser == null) return null;
  try {
    return await Supabase.instance.client.rpc('my_pseudonym') as String;
  } catch (_) {
    return null;
  }
});

/// Server error codes raised by the 020 functions.
const kCommunityErrors = {
  'community_disabled', 'rate_limited', 'not_found',
  'pseudonym_invalid', 'pseudonym_not_allowed', 'pseudonym_taken',
  // 033: Coin bank
  'pro_required', 'cap_not_reached', 'daily_claim_limit', 'bank_empty',
};

/// [code] is one of [kCommunityErrors] or 'network'.
class CommunityFailure implements Exception {
  final String code;
  const CommunityFailure(this.code);
}

Future<dynamic> _call(String fn, Map<String, dynamic> params) async {
  try {
    return await Supabase.instance.client.rpc(fn, params: params);
  } on PostgrestException catch (e) {
    throw CommunityFailure(kCommunityErrors.contains(e.message) ? e.message : 'network');
  } catch (_) {
    throw const CommunityFailure('network');
  }
}

Future<void> shareClaim(String redemptionId) => _call('share_claim', {'p_redemption': redemptionId});
Future<void> shareChallenge(int ledgerId) => _call('share_challenge', {'p_ledger': ledgerId});
Future<void> hidePost(String postId) => _call('hide_post', {'p_post': postId});
Future<void> reportPost(String postId, String reason) =>
    _call('report_post', {'p_post': postId, 'p_reason': reason});
Future<void> blockAuthor(String postId) => _call('block_author', {'p_post': postId});
Future<String> setPseudonym(String name) async => await _call('set_pseudonym', {'p_name': name}) as String;

// ── 033: Coin bank + weekly leaderboard ─────────────────────────────────────

class CoinBank {
  final int balance, earnedToday, cap, claimedToday, claimLimit;
  final bool canClaim;
  final String? reason; // pro_required | cap_not_reached | daily_claim_limit | bank_empty
  const CoinBank({required this.balance, required this.earnedToday, required this.cap,
      required this.claimedToday, required this.claimLimit, required this.canClaim, this.reason});
  factory CoinBank.fromJson(Map<String, dynamic> j) => CoinBank(
        balance: j['balance'] as int, earnedToday: j['earned_today'] as int, cap: j['cap'] as int,
        claimedToday: j['claimed_today'] as int, claimLimit: j['claim_limit'] as int,
        canClaim: j['can_claim'] == true, reason: j['reason'] as String?);
}

class LeaderRow {
  final int rank, coins;
  final String pseudonym;
  final bool isMe;
  const LeaderRow(this.rank, this.pseudonym, this.coins, this.isMe);
}

final coinBankProvider = FutureProvider.autoDispose<CoinBank?>((ref) async {
  ref.watch(authStateProvider);
  if (Supabase.instance.client.auth.currentUser == null) return null;
  try {
    return CoinBank.fromJson(Map<String, dynamic>.from(await Supabase.instance.client.rpc('coin_bank_status') as Map));
  } catch (_) {
    return null;
  }
});

final leaderboardProvider = FutureProvider.autoDispose<List<LeaderRow>?>((ref) async {
  ref.watch(authStateProvider);
  if (Supabase.instance.client.auth.currentUser == null) return null;
  try {
    final rows = await Supabase.instance.client.rpc('leaderboard_week') as List;
    return [for (final r in rows) LeaderRow(r['rank'] as int, r['pseudonym'] as String, r['coins'] as int, r['is_me'] == true)];
  } catch (_) {
    return null;
  }
});

final leaderboardOptInProvider = FutureProvider.autoDispose<bool>((ref) async {
  ref.watch(authStateProvider);
  if (Supabase.instance.client.auth.currentUser == null) return false;
  try {
    return await Supabase.instance.client.rpc('leaderboard_opted_in') == true;
  } catch (_) {
    return false;
  }
});

/// Returns the Coins claimed.
Future<int> claimCoinBank() async =>
    ((await _call('claim_coin_bank', {})) as Map)['claimed'] as int;
Future<void> setLeaderboard(bool on) => _call('set_leaderboard', {'p_on': on});
