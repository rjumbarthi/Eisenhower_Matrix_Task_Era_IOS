import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_provider.dart';

/// Server-authoritative XP total (migration 011: `user_xp`, written only by the
/// `xp_award` trigger on `sync_items`). Read-only here — the app never awards XP.
final totalXpProvider = StreamProvider<int>((ref) {
  ref.watch(authStateProvider); // re-subscribe when the session changes
  final uid = Supabase.instance.client.auth.currentUser?.id;
  if (uid == null) return Stream.value(0);
  return Supabase.instance.client
      .from('user_xp')
      .stream(primaryKey: ['user_id'])
      .eq('user_id', uid)
      .map((rows) => rows.isEmpty ? 0 : (rows.first['total_xp'] as num).toInt());
});

/// Server-authoritative Reward Points balance (migration 012: `user_rp`,
/// written only by the `rp_award` trigger). Separate currency from XP.
final rpBalanceProvider = StreamProvider<int>((ref) {
  ref.watch(authStateProvider);
  final uid = Supabase.instance.client.auth.currentUser?.id;
  if (uid == null) return Stream.value(0);
  return Supabase.instance.client
      .from('user_rp')
      .stream(primaryKey: ['user_id'])
      .eq('user_id', uid)
      .map((rows) => rows.isEmpty ? 0 : (rows.first['balance'] as num).toInt());
});

/// Total XP needed to REACH [level]. Level 1 starts at 0 XP.
///
/// Must be 0 for level 1 and strictly increasing. Earning reference (xp_rules):
/// a Q2 task = 15, a habit check-in = 10, a focus minute = 1, a finished
/// goal = 100; daily caps put a very active day around 600 XP, a typical
/// day ~100.
int xpForLevel(int level) {
  // Quadratic: each level costs 100 XP more than the last. Level 2 ≈ one
  // typical day, level 10 ≈ 45 days. Tune here; levels derive from it.
  return 50 * (level - 1) * level;
}

/// Level for a total, derived from [xpForLevel] so the two can never disagree.
int levelForXp(int totalXp) {
  var level = 1;
  while (xpForLevel(level + 1) <= totalXp) {
    level++;
  }
  return level;
}

/// 0..1 progress through the current level, for a progress ring/bar.
double levelProgress(int totalXp) {
  final level = levelForXp(totalXp);
  final start = xpForLevel(level), end = xpForLevel(level + 1);
  return (totalXp - start) / (end - start);
}
