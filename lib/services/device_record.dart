import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Notes which platform, app version and language this account uses (`user_devices`,
/// migrations 042, 043). Only while "Share usage analytics" is on.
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
      'language': PlatformDispatcher.instance.locale.toLanguageTag(),
      'last_seen': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id,platform');
  } catch (e) {
    debugPrint('[device] not recorded: $e'); // offline: next launch records it
  }
}
