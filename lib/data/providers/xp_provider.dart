import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'ai_access_provider.dart';
import 'auth_provider.dart';

/// Spendable Coin balance (`user_xp.total_xp`; the store lowers it). The
/// currency is called Coins in the UI; tables keep their xp names (027).
/// Read-only here — the app never awards Coins.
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

/// Lifetime Coins earned (`user_xp.lifetime_xp`, migration 027).
// ponytail: second realtime stream on the same row; merge with totalXpProvider if channels add up.
final lifetimeXpProvider = StreamProvider<int>((ref) {
  ref.watch(authStateProvider);
  final uid = Supabase.instance.client.auth.currentUser?.id;
  if (uid == null) return Stream.value(0);
  return Supabase.instance.client
      .from('user_xp')
      .stream(primaryKey: ['user_id'])
      .eq('user_id', uid)
      .map((rows) => rows.isEmpty ? 0 : (rows.first['lifetime_xp'] as num).toInt());
});

/// Coins are a Pro feature (032). Pro sees them; a user whose Pro ended keeps
/// seeing the frozen balance; everyone else (and signed-out) sees an upgrade strip.
final coinsVisibleProvider = Provider<bool>((ref) =>
    ref.watch(isProProvider) || (ref.watch(lifetimeXpProvider).valueOrNull ?? 0) > 0);
