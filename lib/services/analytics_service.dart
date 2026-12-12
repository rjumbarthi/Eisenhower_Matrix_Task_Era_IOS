import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';

/// Lightweight, vendor-agnostic product analytics over PostHog's HTTP capture
/// API. Works on every target (Android / iOS / Windows) with no native SDK, so
/// there's no platform gap. Sends screen views (route patterns, never ids), a
/// few funnel events, and a settings snapshot throttled to ~once/day per user.
///
/// Privacy: disabled when the user opts out (Settings → Privacy), and a no-op
/// until a real PostHog key is set in [AppConfig]. It never throws into the app
/// and never blocks the UI — every network failure is swallowed.
class AnalyticsService {
  AnalyticsService._();
  static final AnalyticsService instance = AnalyticsService._();

  static const _anonKey = 'kaal.analytics.anonId';
  // Last snapshot actually sent (its JSON encoding) and when — together these
  // let us send only on a real change, or at most once/day as a heartbeat if
  // nothing changed in that time. No change + <24h since last send = no event.
  static const _lastSnapshotJsonKey = 'kaal.analytics.lastSettingsSnapshotJson';
  static const _lastSnapshotAtKey = 'kaal.analytics.lastSettingsSnapshotAt';
  static const _snapshotHeartbeat = Duration(days: 1);
  // Account id whose anon → account merge already reached PostHog.
  static const _identifiedKey = 'kaal.analytics.identifiedUserId';

  final _client = http.Client();
  SharedPreferences? _prefs;
  String _anonId = '';
  String _distinctId = '';
  bool _enabled = true;
  bool _initialised = false;
  bool _needsIdentify = false;
  String? _lastScreen;

  /// True on the launch that minted this install's id.
  bool firstLaunch = false;
  Timer? _settingsDebounce;

  bool get _configured =>
      AppConfig.posthogApiKey.isNotEmpty &&
      !AppConfig.posthogApiKey.startsWith('YOUR_');

  /// Loads (or mints) a stable anonymous id. Call once at startup.
  Future<void> init(SharedPreferences prefs) async {
    if (_initialised) return;
    _initialised = true;
    _prefs = prefs;
    // Read the opt-out here: a notification tap is captured before the app
    // (and its setEnabled call) exists.
    _enabled = prefs.getBool('kaal.toggle.analytics') ?? true;
    var anon = prefs.getString(_anonKey);
    if (anon == null || anon.isEmpty) {
      anon = _randomId();
      await prefs.setString(_anonKey, anon);
      firstLaunch = true;
    }
    _anonId = anon;
    _distinctId = anon;
  }

  /// Honor the Settings → Privacy opt-out.
  void setEnabled(bool value) => _enabled = value;
  bool get enabled => _enabled;

  /// Tie subsequent events to the signed-in user. The anon → account merge is
  /// sent with the next [capture], so it obeys the opt-out. Without it every
  /// funnel would split at sign-in.
  void identify(String userId) {
    if (userId.isEmpty || userId == _distinctId) return;
    _distinctId = userId;
    _needsIdentify = _prefs?.getString(_identifiedKey) != userId;
  }

  /// Sign-out: a fresh anonymous id, so the next account on this device is
  /// never merged into the previous user's person.
  Future<void> resetIdentity() async {
    _needsIdentify = false;
    _anonId = _randomId();
    _distinctId = _anonId;
    await _prefs?.setString(_anonKey, _anonId);
    await _prefs?.remove(_identifiedKey);
    await _prefs?.remove(_lastSnapshotJsonKey);
    await _prefs?.remove(_lastSnapshotAtKey);
  }

  /// One `$screen` event per screen change.
  void screen(String name, {String? from}) {
    if (name.isEmpty || name == _lastScreen) return;
    _lastScreen = name;
    capture(r'$screen', props: {r'$screen_name': name, if (from != null) 'from': from});
  }

  /// The visible route as a pattern (`/tasks/taskdetail/:id`), so record ids
  /// never leave the device and views group together.
  static String routeName(RouteMatchList config) {
    if (config.isEmpty) return '';
    final last = config.last;
    return last is ImperativeRouteMatch ? last.matches.fullPath : config.fullPath;
  }

  /// Router listener: register with `router.routerDelegate.addListener`.
  void trackRoute(GoRouter router) {
    final config = router.routerDelegate.currentConfiguration;
    if (config.isEmpty) return;
    final last = config.last;
    final uri = last is ImperativeRouteMatch ? last.matches.uri : config.uri;
    screen(routeName(config), from: uri.queryParameters['from']);
  }

  /// Fire an arbitrary product event. Fire-and-forget.
  Future<void> capture(String event, {Map<String, dynamic>? props}) async {
    if (!_enabled || !_configured || _distinctId.isEmpty) return;
    if (_needsIdentify) {
      _needsIdentify = false;
      if (await _post(r'$identify', {r'$anon_distinct_id': _anonId})) {
        await _prefs?.setString(_identifiedKey, _distinctId);
      } else {
        _needsIdentify = true; // retry with the next event
      }
    }
    await _post(event, props);
  }

  Future<bool> _post(String event, Map<String, dynamic>? props) async {
    final payload = <String, dynamic>{
      'api_key': AppConfig.posthogApiKey,
      'event': event,
      'distinct_id': _distinctId,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'properties': <String, dynamic>{
        '\$lib': 'kaal-flutter',
        'platform': defaultTargetPlatform.name,
        ...?props,
      },
    };
    try {
      final res = await _client.post(
        Uri.parse('${AppConfig.posthogHost}/capture/'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      return res.statusCode == 200;
    } catch (_) {
      // Analytics must never crash or block the app.
      return false;
    }
  }

  /// Records the user's current settings as PostHog *person* properties (via
  /// `$set`) — so later you can query "what % of users have quadColors on" /
  /// "least-picked accent" etc. across the whole user base to decide what to
  /// prune. Sends only when [props] differs from the last snapshot actually
  /// sent, or it's been at least [_snapshotHeartbeat] since that last send
  /// (so a user with unchanged settings still refreshes ~once/day, but a
  /// quiet session between changes produces zero events).
  Future<void> _maybeSendSnapshot(Map<String, dynamic> props) async {
    final prefs = _prefs;
    final json = jsonEncode(props);
    if (prefs != null) {
      final lastJson = prefs.getString(_lastSnapshotJsonKey);
      final lastAtMs = prefs.getInt(_lastSnapshotAtKey);
      final changed = lastJson != json;
      final stale = lastAtMs == null ||
          DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(lastAtMs)) >=
              _snapshotHeartbeat;
      if (!changed && !stale) return;
      await prefs.setString(_lastSnapshotJsonKey, json);
      await prefs.setInt(_lastSnapshotAtKey, DateTime.now().millisecondsSinceEpoch);
    }
    await capture('settings_snapshot', props: {r'$set': props});
  }

  /// Entry point for both the launch-time snapshot and every in-session
  /// settings change. Debounced so a slider drag (wallpaper dim) or rapid
  /// toggling doesn't spam a request per tick — only the settled state after
  /// 2s of inactivity is considered; [_maybeSendSnapshot] then decides
  /// whether it's actually worth sending.
  void captureSettingsSnapshot(Map<String, dynamic> props, {bool immediate = false}) {
    _settingsDebounce?.cancel();
    if (immediate) {
      _maybeSendSnapshot(props);
      return;
    }
    _settingsDebounce = Timer(const Duration(seconds: 2), () => _maybeSendSnapshot(props));
  }

  String _randomId() {
    final r = Random.secure();
    final bytes = List<int>.generate(16, (_) => r.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}
