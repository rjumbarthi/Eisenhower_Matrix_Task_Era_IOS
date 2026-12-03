import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

/// The store native widgets read: home_widget on phones, our own channel on
/// macOS (macos/Runner/WidgetChannel.swift), which the plugin doesn't support.
class WidgetIO {
  WidgetIO._();

  static const channel = MethodChannel('taskera/widgets');
  static bool get isMac => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  static Future<void> init() async {
    if (!isMac) await HomeWidget.setAppGroupId('group.com.port443.kaal');
  }

  static Future<void> save(String key, String value) => isMac
      ? channel.invokeMethod<void>('save', {'key': key, 'value': value})
      : HomeWidget.saveWidgetData<String>(key, value);

  static Future<String?> get(String key) => isMac
      ? channel.invokeMethod<String>('get', {'key': key})
      : HomeWidget.getWidgetData<String>(key);

  static Future<void> reload({String? iOSName, String? androidName}) => isMac
      ? channel.invokeMethod<void>('reload')
      : HomeWidget.updateWidget(iOSName: iOSName, androidName: androidName);
}
