import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../data/database.dart' show Task;
import '../util/platform_layout.dart';
import 'matrix_widget_bridge.dart';

/// Pushes the current "Do This Task Now" task into the native home-screen widget
/// (Android AppWidget / iOS WidgetKit) via the home_widget shared store.
/// No-op on desktop/web where the plugin isn't available.
class DtnWidgetBridge {
  DtnWidgetBridge._();

  static const _appGroupId = 'group.com.port443.kaal'; // iOS App Group

  static Future<void> update({
    required String title,
    required String meta,
    String? focusToday,
    List<Task> tasks = const [],
  }) async {
    if (kIsWeb || isDesktop) return;
    try {
      await HomeWidget.setAppGroupId(_appGroupId);
      await HomeWidget.saveWidgetData<String>('dtn_title', title);
      await HomeWidget.saveWidgetData<String>('dtn_meta', meta);
      // iOS interactive widgets — see ios/DtnWidget/WidgetActions.swift.
      await HomeWidget.saveWidgetData<String>('dtn_tasks', jsonEncode([
        for (final t in tasks.take(6)) {'id': t.id, 'title': t.title, 'q': t.quadrant},
      ]));
      await HomeWidget.saveWidgetData<String>('dtn_count', '${tasks.length}');
      if (focusToday != null) {
        await HomeWidget.saveWidgetData<String>('dtn_focus_today', focusToday);
      }
      await HomeWidget.updateWidget(
        androidName: 'DtnWidgetProvider',
        iOSName: 'DtnWidget',
      );
    } catch (_) {
      // Widget bridge is best-effort; never break the app over it.
    }
  }

  static Future<void> clear() =>
      update(title: 'Nothing queued', meta: 'Do This Task Now');

  /// Button taps made on an iOS widget since the app last looked, then clears them.
  static Future<List<(String, int)>> takeActions() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return const [];
    try {
      await HomeWidget.setAppGroupId(_appGroupId);
      final raw = await HomeWidget.getWidgetData<String>('dtn_actions');
      if (raw == null || raw.isEmpty) return const [];
      await HomeWidget.saveWidgetData<String>('dtn_actions', '');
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
