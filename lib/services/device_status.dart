import 'dart:convert';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the phone says right now: are notifications allowed, and which widgets
/// are placed. Null where the platform can't tell.
typedef DeviceStatus = ({bool? notificationsOn, List<String>? widgets});

const _lastStatusKey = 'kaal.analytics.lastDeviceStatus';

Future<List<String>?> readWidgets() async {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) {
    return null;
  }
  try {
    final placed = await HomeWidget.getInstalledWidgets();
    return [
      for (final w in placed)
        w.androidClassName?.split('.').last ?? '${w.iOSKind} ${w.iOSFamily}',
    ]..sort();
  } catch (e) {
    debugPrint('[device] widgets not read: $e');
    return null;
  }
}

typedef DeviceModel = ({String model, String os, bool physical});

/// Phone model and OS version. Null off Android and iOS.
Future<DeviceModel?> readDeviceModel() async {
  if (kIsWeb) return null;
  try {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        final a = await DeviceInfoPlugin().androidInfo;
        return (
          model: '${a.manufacturer} ${a.model}',
          os: 'Android ${a.version.release}',
          physical: a.isPhysicalDevice,
        );
      case TargetPlatform.iOS:
        final i = await DeviceInfoPlugin().iosInfo;
        return (
          model: i.utsname.machine, // e.g. iPhone15,2
          os: '${i.systemName} ${i.systemVersion}',
          physical: i.isPhysicalDevice,
        );
      default:
        return null;
    }
  } catch (e) {
    debugPrint('[device] model not read: $e');
    return null;
  }
}

/// The events for what changed since the last check. Nothing on the first one:
/// there is no earlier state to compare with.
Map<String, Map<String, dynamic>> statusChanges(
    DeviceStatus? before, DeviceStatus now) {
  final events = <String, Map<String, dynamic>>{};
  if (before == null) return events;
  if (before.notificationsOn != null &&
      now.notificationsOn != null &&
      before.notificationsOn != now.notificationsOn) {
    events['notifications_changed'] = {'on': now.notificationsOn};
  }
  final old = before.widgets, current = now.widgets;
  if (old != null && current != null && !listEquals(old, current)) {
    // Counted, not a set: the same widget can be placed twice.
    final added = [...current];
    final removed = [...old]..removeWhere(added.remove);
    events['widgets_changed'] = {'added': added, 'removed': removed};
  }
  return events;
}

/// Returns the changes since the last call and remembers [now].
Future<Map<String, Map<String, dynamic>>> takeStatusChanges(
    SharedPreferences prefs, DeviceStatus now) async {
  DeviceStatus? before;
  final saved = prefs.getString(_lastStatusKey);
  if (saved != null) {
    final json = jsonDecode(saved) as Map<String, dynamic>;
    before = (
      notificationsOn: json['notificationsOn'] as bool?,
      widgets: (json['widgets'] as List?)?.cast<String>(),
    );
  }
  await prefs.setString(_lastStatusKey,
      jsonEncode({'notificationsOn': now.notificationsOn, 'widgets': now.widgets}));
  return statusChanges(before, now);
}
