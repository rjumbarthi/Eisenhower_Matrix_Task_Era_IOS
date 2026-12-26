import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

String _sentKey(String owner) => 'ai_context_sent:$owner';

/// What a connected AI app needs to know about this user; null without consent
/// or when [owner]'s last upload already says the same.
/// Empty quadrant names mean the app's defaults.
Map<String, dynamic>? aiContextItem(
    SharedPreferences prefs, String owner, int offsetMinutes, int nowMs) {
  if (prefs.getBool('connect_ai_agreed') != true) return null;
  final data = {
    'quadrant_names': prefs.getStringList('kaal.quadNames') ?? const ['', '', '', ''],
    'utc_offset_minutes': offsetMinutes,
  };
  if (prefs.getString(_sentKey(owner)) == jsonEncode(data)) return null;
  return {
    'uid': 'ai_context',
    'kind': 'ai_context',
    'data': data,
    'updated_at': nowMs,
    'deleted': false,
  };
}

Future<void> markAiContextSent(SharedPreferences prefs, String owner, Map<String, dynamic> item) =>
    prefs.setString(_sentKey(owner), jsonEncode(item['data']));
