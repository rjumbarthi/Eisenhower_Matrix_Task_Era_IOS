import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/progression/local_xp.dart';
import 'auth_provider.dart';
import 'database_provider.dart';
import 'goals_provider.dart';
import 'habits_provider.dart';
import 'tasks_provider.dart';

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

/// Life skills, in display order. Keys match the `user_skill_xp` view
/// (migration 013), which splits the XP ledger by rule. Skills show XP earned;
/// store spends (migration 023) lower only the total, so they can sum above it.
const kSkills = ['planning', 'execution', 'consistency', 'focus', 'achievement'];

/// XP per skill. Views have no realtime, so refetch whenever total XP moves.
final skillXpProvider = FutureProvider<Map<String, int>>((ref) async {
  ref.watch(totalXpProvider);
  final uid = Supabase.instance.client.auth.currentUser?.id;
  if (uid == null) return const {};
  final rows = await Supabase.instance.client
      .from('user_skill_xp').select('skill, xp').eq('user_id', uid);
  return {for (final r in rows) r['skill'] as String: (r['xp'] as num).toInt()};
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

/// Avatar frame earned by level (Phase 7). Unlocks only — nothing is sold and
/// nothing already available is locked. Returns the palette index into
/// `kKaalAvatarColors`, or null below the first tier.
int? avatarFrameForLevel(int level) {
  const tiers = [(30, 4), (20, 3), (10, 1), (5, 2)]; // (min level, colour idx)
  for (final (min, idx) in tiers) {
    if (level >= min) return idx;
  }
  return null;
}

/// Everything the progress UI shows, from one place.
class Progression {
  final int totalXp;
  final Map<String, int> skills;
  final int rp;
  /// True when the numbers come from the server (signed in). Local-storage
  /// users get on-device XP and no RP — RP needs server-verified streaks.
  final bool synced;
  const Progression({required this.totalXp, required this.skills, required this.rp, required this.synced});

  int get level => levelForXp(totalXp);
  int get toNextLevel => xpForLevel(level + 1) - totalXp;
  double get levelPct => levelProgress(totalXp);
}

final _allFocusSessionsProvider = StreamProvider((ref) =>
    ref.watch(appDatabaseProvider).focusDao.watchSessionsInRange(DateTime(2000), DateTime(2200)));

final progressionProvider = Provider<Progression>((ref) {
  if (ref.watch(currentUserProvider) != null) {
    return Progression(
      totalXp: ref.watch(totalXpProvider).valueOrNull ?? 0,
      skills: ref.watch(skillXpProvider).valueOrNull ?? const {},
      rp: ref.watch(rpBalanceProvider).valueOrNull ?? 0,
      synced: true,
    );
  }
  final skills = computeLocalSkillXp(
    tasks: ref.watch(allTasksProvider).valueOrNull ?? const [],
    habitLogs: ref.watch(allHabitLogsInRangeProvider((DateTime(2000), DateTime(2200)))).valueOrNull ?? const [],
    focusSessions: ref.watch(_allFocusSessionsProvider).valueOrNull ?? const [],
    goals: ref.watch(goalsProvider).valueOrNull ?? const [],
    habitCategories: {
      for (final h in ref.watch(habitsProvider).valueOrNull ?? const []) h.id: h.category,
    },
  );
  return Progression(
      totalXp: skills.values.fold(0, (a, b) => a + b), skills: skills, rp: 0, synced: false);
});
