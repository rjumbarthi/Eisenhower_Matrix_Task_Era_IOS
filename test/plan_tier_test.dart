import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaal_app/data/providers/ai_access_provider.dart';
import 'package:kaal_app/settings/prefs_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Plans (migration 030): Basic is paid and ad-free but never Pro.
Future<(bool pro, bool adFree)> plan(Map<String, Object?>? cached) async {
  SharedPreferences.setMockInitialValues(
      cached == null ? {} : {'kaal.proEntitlement': jsonEncode(cached)});
  final c = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(await SharedPreferences.getInstance()),
  ]);
  addTearDown(c.dispose);
  return (c.read(isProProvider), c.read(isAdFreeProvider));
}

void main() {
  test('Free: no entitlement → ads, no Pro', () async {
    expect(await plan(null), (false, false));
  });

  test('Basic: ad-free, not Pro', () async {
    expect(await plan({'status': 'active', 'willRenew': true, 'plan': 'basic'}), (false, true));
  });

  test('Pro: Pro and ad-free', () async {
    expect(await plan({'status': 'active', 'willRenew': true, 'plan': 'pro'}), (true, true));
  });

  test('a cache from before plans existed is Pro (every purchase then was Pro)', () async {
    expect(await plan({'status': 'active', 'willRenew': true}), (true, true));
  });

  test('expired Pro is Free again', () async {
    expect(await plan({'status': 'expired', 'willRenew': false, 'plan': 'pro'}), (false, false));
  });

  test('server row carries the plan', () {
    final e = ProEntitlement.fromRow({'is_pro': true, 'plan': 'basic', 'status': 'active'});
    expect(e.plan, 'basic');
    expect(e.isActive, isTrue);
  });
}
