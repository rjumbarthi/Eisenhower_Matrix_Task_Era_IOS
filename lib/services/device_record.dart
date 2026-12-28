import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Notes which platform and app version this account uses (`user_devices`,
/// migration 042). Only while "Share usage analytics" is on.
Future<void> recordDevice(SupabaseClient client,
    {required bool enabled, required String appVersion}) async {
  if (!enabled) return;
  final uid = client.auth.currentUser?.id;
  if (uid == null) return;
  try {
    await client.from('user_devices').upsert({
      'user_id': uid,
      'platform': kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase(),
      'app_version': appVersion,
      'last_seen': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id,platform');
  } catch (e) {
    debugPrint('[device] not recorded: $e'); // offline: next launch records it
  }
}
