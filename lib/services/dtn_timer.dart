import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/prefs_provider.dart';

/// Default focus length when a task has no allocated time.
int dtnSessionMins(int? allocatedMin, int quadrant) =>
    allocatedMin ?? switch (quadrant) { 1 => 25, 2 => 50, _ => 15 };

/// The Do The Next focus countdown, stored as timestamps in SharedPreferences.
/// The Focus card, the DTN notification's Start/Pause buttons (which run in a
/// background isolate) and the watch all drive this one timer — nothing ticks,
/// so it keeps correct time while the app is suspended or killed.
class DtnTimer {
  final int taskId;
  final int totalSec;
  final int bankedSec;       // time run before the current stretch
  final int? runningSinceMs; // null = paused

  const DtnTimer({
    required this.taskId,
    required this.totalSec,
    this.bankedSec = 0,
    this.runningSinceMs,
  });

  factory DtnTimer.start(int taskId, int totalSec, DateTime now) => DtnTimer(
      taskId: taskId, totalSec: totalSec,
      runningSinceMs: now.millisecondsSinceEpoch);

  bool get running => runningSinceMs != null;

  int elapsedAt(DateTime now) => (bankedSec +
          (running ? (now.millisecondsSinceEpoch - runningSinceMs!) ~/ 1000 : 0))
      .clamp(0, totalSec);

  int remainingAt(DateTime now) => totalSec - elapsedAt(now);

  /// When the countdown reaches zero (null while paused).
  DateTime? get endsAt => running
      ? DateTime.fromMillisecondsSinceEpoch(
          runningSinceMs! + (totalSec - bankedSec) * 1000)
      : null;

  DtnTimer pausedAt(DateTime now) => running
      ? DtnTimer(taskId: taskId, totalSec: totalSec, bankedSec: elapsedAt(now))
      : this;

  DtnTimer resumedAt(DateTime now) => running
      ? this
      : DtnTimer(taskId: taskId, totalSec: totalSec, bankedSec: bankedSec,
          runningSinceMs: now.millisecondsSinceEpoch);

  // ── Persistence (safe to call from the notification background isolate) ──
  static const prefsKey = 'kaal.dtn.timer';

  static DtnTimer? read(SharedPreferences p) {
    final raw = p.getString(prefsKey);
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return DtnTimer(
        taskId: m['taskId'] as int,
        totalSec: m['totalSec'] as int,
        bankedSec: m['bankedSec'] as int,
        runningSinceMs: m['runningSinceMs'] as int?,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(SharedPreferences p, DtnTimer? t) => t == null
      ? p.remove(prefsKey)
      : p.setString(prefsKey, jsonEncode({
          'taskId': t.taskId, 'totalSec': t.totalSec,
          'bankedSec': t.bankedSec, 'runningSinceMs': t.runningSinceMs,
        }));
}

class DtnTimerNotifier extends Notifier<DtnTimer?> {
  SharedPreferences get _p => ref.read(sharedPreferencesProvider);

  @override
  DtnTimer? build() => DtnTimer.read(_p);

  /// Pick up changes made by notification buttons in the background isolate.
  Future<void> reload() async {
    await _p.reload();
    state = DtnTimer.read(_p);
  }

  void _set(DtnTimer? t) {
    state = t;
    DtnTimer.write(_p, t);
  }

  void start(int taskId, int totalSec) =>
      _set(DtnTimer.start(taskId, totalSec, DateTime.now()));
  void pause()  { if (state != null) _set(state!.pausedAt(DateTime.now())); }
  void resume() { if (state != null) _set(state!.resumedAt(DateTime.now())); }
  void clear()  => _set(null);
}

final dtnTimerProvider =
    NotifierProvider<DtnTimerNotifier, DtnTimer?>(DtnTimerNotifier.new);
