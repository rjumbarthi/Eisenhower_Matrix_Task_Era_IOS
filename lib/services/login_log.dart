import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'device_status.dart';

const _installKey = 'kaal.security.installId';

/// A random id for this install; apps cannot read the IMEI.
Future<String> installId(SharedPreferences prefs) async {
  var id = prefs.getString(_installKey);
  if (id == null) {
    final random = Random.secure();
    id = List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    await prefs.setString(_installKey, id);
  }
  return id;
}

/// Mobile network name. Android only: iOS no longer tells apps.
Future<String?> _carrier() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    return await const MethodChannel('taskera/device').invokeMethod<String>('carrier');
  } catch (e) {
    debugPrint('[security] carrier not read: $e');
    return null;
  }
}

/// "wifi", "mobile", "vpn"... Never the network's name.
Future<String?> _network() async {
  try {
    final types = await Connectivity().checkConnectivity();
    return types.map((t) => t.name).join('+');
  } catch (e) {
    debugPrint('[security] network not read: $e');
    return null;
  }
}

/// Records this device against the signed-in account (`login_events`, migration
/// 046). A security log, so it does not depend on "Share usage analytics".
Future<void> logLogin(SupabaseClient client,
    {required SharedPreferences prefs,
    required String appVersion,
    DeviceModel? device}) async {
  if (client.auth.currentUser == null) return;
  try {
    await client.rpc('log_login', params: {
      'p_install_id': await installId(prefs),
      'p_model': device?.model ?? (kIsWeb ? 'web' : defaultTargetPlatform.name),
      'p_os': device?.os,
      'p_physical': device?.physical,
      'p_carrier': await _carrier(),
      'p_app_version': appVersion,
      'p_network': await _network(),
    });
  } catch (e) {
    debugPrint('[security] login not logged: $e'); // offline: next open logs it
  }
}
