import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/database.dart' show Task;
import '../util/platform_layout.dart';
import 'matrix_widget_bridge.dart';
import 'widget_io.dart';

/// Pushes the current "Do This Task Now" task into the native home-screen widget
/// (Android AppWidget / iOS WidgetKit) via the home_widget shared store.
/// No-op on Windows, Linux and web, where the plugin isn't available.
class DtnWidgetBridge {
  DtnWidgetBridge._();

  static const _pinChannel = MethodChannel('taskera/home_widget_pin');

  /// Requests Android's launcher to pin the installed Do This Task Now widget.
  /// The launcher may show its own confirmation and the user can decline.
  static Future<bool> requestPin() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      return await _pinChannel.invokeMethod<bool>('requestPin') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> update({
    required String title,
    required String meta,
    String? focusToday,
    List<Task> tasks = const [],
    Map<String, dynamic> look = const {},
  }) async {
    if (kIsWeb || (isDesktop && !WidgetIO.isMac)) return;
    try {
      await WidgetIO.init();
      await WidgetIO.save('dtn_title', title);
      await WidgetIO.save('dtn_meta', meta);
      // iOS interactive widgets — see ios/DtnWidget/WidgetActions.swift.
      await WidgetIO.save('dtn_tasks', jsonEncode([
        for (final t in tasks.take(6)) {'id': t.id, 'title': t.title, 'q': t.quadrant},
      ]));
      await WidgetIO.save('dtn_count', '${tasks.length}');
      // Read by the Android widget (DtnWidgetProvider.kt); iOS gets `look` in the board.
      for (final e in look.entries) {
        await WidgetIO.save('look_${e.key}', '${e.value}');
      }
      if (focusToday != null) {
        await WidgetIO.save('dtn_focus_today', focusToday);
      }
      await WidgetIO.reload(
        androidName: 'DtnWidgetProvider',
        iOSName: 'DtnWidget',
      );
    } catch (_) {
      // Widget bridge is best-effort; never break the app over it.
    }
  }

  /// Button taps made on an iOS or macOS widget since the app last looked, then clears them.
  static Future<List<(String, int)>> takeActions() async {
    if (!MatrixWidgetBridge.supported) return const [];
    try {
      await WidgetIO.init();
      final raw = await WidgetIO.get('dtn_actions');
      if (raw == null || raw.isEmpty) return const [];
      await WidgetIO.save('dtn_actions', '');
      MatrixWidgetBridge.invalidate();
      return parseWidgetActions(raw);
    } catch (_) {
      return const [];
    }
  }
}

/// "done:12,start:3" → [('done', 12), ('start', 3)]; malformed parts are dropped.
List<(String, int)> parseWidgetActions(String raw) => [
      for (final part in raw.split(','))
        if (part.split(':') case [final action, final id])
          if (int.tryParse(id) case final id?) (action, id),
    ];
