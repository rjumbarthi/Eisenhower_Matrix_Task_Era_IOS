import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'device_status.dart';

/// Notes which platform, app version and language this account uses (`user_devices`,
/// migrations 042-045). Only while "Share usage analytics" is on.
Future<void> recordDevice(SupabaseClient client,
    {required bool enabled,
    required String appVersion,
    bool? notificationsOn,
    List<String>? widgets,
    DeviceModel? device}) async {
  if (!enabled) return;
  final uid = client.auth.currentUser?.id;
  if (uid == null) return;
  try {
    await client.from('user_devices').upsert({
      'user_id': uid,
      'platform': kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase(),
      'app_version': appVersion,
      'language': PlatformDispatcher.instance.locale.toLanguageTag(),
      if (notificationsOn != null) 'notifications_on': notificationsOn,
      if (widgets != null) 'widgets': widgets,
      if (device != null) ...{
        'device_model': device.model,
        'os_version': device.os,
        'is_physical': device.physical,
      },
      'last_seen': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id,platform');
  } catch (e) {
    debugPrint('[device] not recorded: $e'); // offline: next launch records it
  }
}
