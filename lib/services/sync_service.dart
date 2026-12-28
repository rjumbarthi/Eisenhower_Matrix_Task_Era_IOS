import 'dart:async';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/database.dart';
import '../data/providers/database_provider.dart';
import '../data/sync_store.dart';
import '../settings/kaal_settings.dart';
import 'ai_context.dart';

/// Keeps this device in step with the user's others through Supabase
/// `sync_items` (migration 008). Local-first: [SyncStore] tracks edits made
/// offline; the newest edit of an item wins.
class SyncService {
  SyncService(this._db, this._client, {bool Function()? enabled})
      : _store = SyncStore(_db),
        _enabled = enabled ?? (() => true);

  /// Settings → "Cloud sync". Off: nothing is sent or fetched; edits stay
  /// marked dirty and go up when it is switched back on.
  final bool Function() _enabled;

  final AppDatabase _db;
  final SupabaseClient _client;
  final SyncStore _store;
  static const _page = 500;

  String? get _uid => _client.auth.currentUser?.id;

  /// Why the last sync failed; null when it succeeded.
  Object? lastError;

  Future<void>? _running;
  bool _again = false;

  /// Pull, push, pull. Overlapping calls share one run plus one follow-up.
  Future<void> syncAll() {
    if (!_enabled()) return Future.value();
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    do {
      _again = false;
      if (!_enabled()) return; // switched off while a follow-up was queued
      final owner = _uid;
      if (owner == null) return;
      try {
        lastError = null;
        await _pull(owner);
        await _push(owner);
        final now = DateTime.now();
        final prefs = await SharedPreferences.getInstance();
        final ai = aiContextItem(
            prefs, owner, now.timeZoneOffset.inMinutes, now.millisecondsSinceEpoch);
        if (ai != null && _uid == owner) {
          await _client.rpc('sync_push', params: {'items': [ai]});
          await markAiContextSent(prefs, owner, ai);
        }
        await _pull(owner);
      } catch (e) {
        lastError = e; // offline or server error — edits stay queued locally
        debugPrint('[sync] failed: $e');
      }
    } while (_again);
  }

  Future<void> _pull(String owner) async {
    var cursor = await _store.cursor(owner);
    final items = <SyncItem>[];
    while (true) {
      final rows = await _client
          .from('sync_items')
          .select()
          .eq('user_id', owner)
          .gt('seq', cursor)
          .order('seq', ascending: true)
          .limit(_page);
      if (rows.isEmpty) break;
      items.addAll(rows.map(SyncItem.fromJson));
      cursor = (rows.last['seq'] as num).toInt();
    }
    if (items.isNotEmpty && _uid == owner) await _store.apply(owner, items, cursor);
  }

  Future<void> _push(String owner) async {
    final all = await _store.changes(owner);
    for (var i = 0; i < all.length; i += 200) {
      if (_uid != owner) return; // signed out or switched account mid-sync
      final batch = all.skip(i).take(200).toList();
      try {
        await _client.rpc('sync_push', params: {'items': batch});
        await _store.markPushed(owner, batch);
      } on PostgrestException catch (e) {
        // Only a data error can be one item's fault (class 22/23).
        if (!RegExp(r'^2[23]').hasMatch(e.code ?? '')) rethrow;
        for (final one in batch) {
          if (_uid != owner) return;
          try {
            await _client.rpc('sync_push', params: {'items': [one]});
            await _store.markPushed(owner, [one]);
          } on PostgrestException catch (e) {
            lastError = e;
            debugPrint('[sync] rejected ${one.kind} ${one.uid}: ${e.message}');
          }
        }
      }
    }
  }

  RealtimeChannel? _channel;
  StreamSubscription<void>? _edits;
  Timer? _debounce;

  void _soon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), syncAll);
  }

  /// Sync shortly after local edits, and when another device pushes.
  void startRealtime() {
    if (!_enabled()) return;
    final uid = _uid;
    if (uid == null || _channel != null) return;
    _edits = _db.tableUpdates(TableUpdateQuery.any()).listen((_) async {
      // Applying a pull also lands here; only real pending edits need a sync.
      if ((await _store.changes(uid)).isNotEmpty) _soon();
    });
    _channel = _client.channel('sync_$uid').onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'sync_items',
          filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq, column: 'user_id', value: uid),
          callback: (_) => _soon(),
        )..subscribe();
  }

  Future<void> stopRealtime() async {
    _debounce?.cancel();
    await _edits?.cancel();
    _edits = null;
    final ch = _channel;
    _channel = null;
    if (ch != null) await _client.removeChannel(ch);
  }
}

final syncServiceProvider = Provider<SyncService>(
    (ref) => SyncService(ref.watch(appDatabaseProvider), Supabase.instance.client,
        enabled: () => ref.read(kaalSettingsProvider).sw('cloudSync')));
