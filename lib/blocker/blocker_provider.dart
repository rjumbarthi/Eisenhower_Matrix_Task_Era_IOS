import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers/ai_access_provider.dart';
import '../data/providers/dtn_provider.dart';
import '../data/providers/feature_flags_provider.dart';
import '../settings/prefs_provider.dart';
import 'block_rule.dart';

const blockerChannel = MethodChannel('taskera/blocker');

const _kRules = 'kaal.blocker.rules';
const _kFocusLock = 'kaal.blocker.focusLock';
const _kFocusApps = 'kaal.blocker.focusApps';
const _kFocusUntil = 'kaal.blocker.focusUntilMs';

bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Calls native code, or returns null where there is none.
Future<T?> blockerInvoke<T>(String method, [Object? args]) async {
  if (!_android) return null;
  try {
    return await blockerChannel.invokeMethod<T>(method, args);
  } on MissingPluginException {
    return null;
  }
}

class BlockerStatus {
  final bool available, enabled;
  final Set<String> reelApps;
  const BlockerStatus({this.available = false, this.enabled = false, this.reelApps = const {}});
}

final blockerStatusProvider = FutureProvider<BlockerStatus>((ref) async {
  final m = await blockerInvoke<Map>('status');
  if (m == null) return const BlockerStatus();
  return BlockerStatus(
    available: m['available'] == true,
    enabled: m['enabled'] == true,
    reelApps: ((m['reelApps'] as List?) ?? const []).cast<String>().toSet(),
  );
});

/// Whether to show the App blocker at all.
final blockerVisibleProvider = Provider<bool>((ref) =>
    (ref.watch(blockerStatusProvider).valueOrNull?.available ?? false) &&
    (kDebugMode || ref.watch(featureEnabledProvider('app_blocker'))));

/// Package name to app label, for every launchable app that can be blocked.
final blockableAppsProvider = FutureProvider<Map<String, String>>((ref) async {
  final list = await blockerInvoke<List>('apps') ?? const [];
  return {for (final a in list.cast<Map>()) a['pkg'] as String: a['label'] as String};
});

class BlockerState {
  final List<BlockRule> rules;
  final bool focusLock;
  final List<String> focusApps;
  final bool unreadable; // stored rules couldn't be read: nothing is blocked

  const BlockerState({
    this.rules = const [],
    this.focusLock = false,
    this.focusApps = const [],
    this.unreadable = false,
  });
}

class BlockerNotifier extends Notifier<BlockerState> {
  @override
  BlockerState build() {
    // Native code holds a copy, so refresh it when Pro or the next task changes.
    ref.listen(isProProvider, (_, _) => push());
    ref.listen(dtnTaskProvider, (_, _) => push());
    final p = ref.read(sharedPreferencesProvider);
    final rules = decodeRules(p.getString(_kRules));
    Future.microtask(push);
    return BlockerState(
      rules: rules ?? const [],
      unreadable: rules == null,
      focusLock: p.getBool(_kFocusLock) ?? false,
      focusApps: p.getStringList(_kFocusApps) ?? const [],
    );
  }

  /// Adds the rule, or replaces the one with the same id.
  Future<void> save(BlockRule rule) => _setRules([
        for (final r in state.rules) r.id == rule.id ? rule : r,
        if (!state.rules.any((r) => r.id == rule.id)) rule,
      ]);

  Future<void> remove(String id) => _setRules([...state.rules.where((r) => r.id != id)]);

  Future<void> _setRules(List<BlockRule> rules) async {
    state = BlockerState(rules: rules, focusLock: state.focusLock, focusApps: state.focusApps);
    await ref.read(sharedPreferencesProvider).setString(_kRules, encodeRules(rules));
    await push();
  }

  Future<void> setFocus({bool? lock, List<String>? apps}) async {
    state = BlockerState(
      rules: state.rules,
      focusLock: lock ?? state.focusLock,
      focusApps: apps ?? state.focusApps,
      unreadable: state.unreadable,
    );
    final p = ref.read(sharedPreferencesProvider);
    await p.setBool(_kFocusLock, state.focusLock);
    await p.setStringList(_kFocusApps, state.focusApps);
    await push();
  }

  /// When the focus-session popup's timer ends; null when paused or closed.
  /// Pomodoro needs no call: Android reads its saved state directly.
  Future<void> setFocusUntil(DateTime? end) async {
    await ref.read(sharedPreferencesProvider).setInt(_kFocusUntil, end?.millisecondsSinceEpoch ?? 0);
    await push();
  }

  Future<void> push() async {
    if (!_android) return;
    await blockerInvoke<void>(
      'apply',
      jsonEncode({
        'rules': [for (final r in effectiveRules(state.rules, ref.read(isProProvider))) r.toJson()],
        'focusLock': state.focusLock,
        'focusApps': state.focusApps,
        'focusUntilMs': ref.read(sharedPreferencesProvider).getInt(_kFocusUntil) ?? 0,
        'topTask': ref.read(dtnTaskProvider)?.title ?? '',
      }),
    );
  }
}

final blockerProvider = NotifierProvider<BlockerNotifier, BlockerState>(BlockerNotifier.new);
