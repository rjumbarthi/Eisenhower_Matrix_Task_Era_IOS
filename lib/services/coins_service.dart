import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Local coin-earning tracker for the monthly cap UX.
/// 1 coin = $0.01. Pro monthly cap = 300 (≈ $3/month after cuts).
///
/// Once the monthly cap is hit, users can claim from the community
/// coins bank once per day. Claim amount = 2 × daily average
/// (300 ÷ 30 × 2 = 20 coins/day), so active users get a meaningful
/// top-up without draining the shared pool.
class CoinsService {
  static final CoinsService instance = CoinsService._();
  CoinsService._();

  static const int monthlyCapPro = 300;
  static const int _daysInMonth = 30;

  /// Daily average coins a pro user earns at full capacity.
  static int get dailyAvg => (monthlyCapPro / _daysInMonth).round(); // 10

  /// Coins granted per bank claim = 2× daily average.
  static int get bankClaimAmount => dailyAvg * 2; // 20

  /// Coins per quadrant when a task is completed.
  static const Map<int, int> taskCoins = {1: 5, 2: 3, 3: 2, 4: 1};

  String _monthKey() {
    final d = DateTime.now();
    return 'coins_earned_${d.year}_${d.month.toString().padLeft(2, '0')}';
  }

  String _claimDayKey() {
    final d = DateTime.now();
    return 'coins_bank_claim_${d.year}_${d.month.toString().padLeft(2, '0')}_${d.day.toString().padLeft(2, '0')}';
  }

  Future<int> earnedThisMonth() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_monthKey()) ?? 0;
  }

  Future<bool> capReached() async =>
      (await earnedThisMonth()) >= monthlyCapPro;

  /// Whether the user can claim from the bank right now:
  /// cap must be hit AND they haven't claimed today yet.
  Future<bool> canClaimFromBank() async {
    if (!await capReached()) return false;
    final p = await SharedPreferences.getInstance();
    return !(p.getBool(_claimDayKey()) ?? false);
  }

  /// Claim from the community bank (once per day, after cap).
  /// Returns the amount awarded, or 0 if not eligible.
  Future<int> claimFromBank() async {
    if (!await canClaimFromBank()) return 0;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_claimDayKey(), true);
    await award(bankClaimAmount, reason: 'bank_claim');
    return bankClaimAmount;
  }

  Future<void> award(int amount, {String reason = ''}) async {
    final p = await SharedPreferences.getInstance();
    final key = _monthKey();
    await p.setInt(key, (p.getInt(key) ?? 0) + amount);
    _syncSupabase(amount, reason);
  }

  void _syncSupabase(int amount, String reason) {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    unawaited(
      Supabase.instance.client
          .rpc('award_coins', params: {
            'p_user_id': uid,
            'p_amount': amount,
            'p_reason': reason,
          })
          .catchError((_) {}),
    );
  }
}
