import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'analytics_service.dart';

/// Sentry DSN, injected at build time: `--dart-define=SENTRY_DSN=https://…`.
/// Builds without it (local runs, CI) never initialise Sentry.
const _dsn = String.fromEnvironment('SENTRY_DSN');

/// Call once, right after `WidgetsFlutterBinding.ensureInitialized()` and
/// BEFORE any other `FlutterError.onError` / `platformDispatcher.onError`
/// handler is installed, so those handlers can chain to Sentry's.
Future<void> initCrashReporting() async {
  if (_dsn.isEmpty) return;
  await SentryFlutter.init((o) {
    o.dsn = _dsn;
    o.environment = kReleaseMode ? 'production' : 'debug';
    o.sendDefaultPii = false; // no IPs, emails or device names
    // Same Settings → Privacy switch as product analytics.
    o.beforeSend = (event, hint) => AnalyticsService.instance.enabled ? event : null;
  });
}

/// Pseudonymous Supabase user id only (same id PostHog gets) — never email.
void setCrashUser(String? userId) {
  if (_dsn.isEmpty) return;
  Sentry.configureScope(
      (s) => s.setUser(userId == null || userId.isEmpty ? null : SentryUser(id: userId)));
}
