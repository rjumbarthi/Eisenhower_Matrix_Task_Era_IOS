import FlutterMacOS
import WidgetKit

/// What the home_widget plugin does on iOS and Android, for macOS widgets.
/// Used by lib/services/widget_io.dart.
enum WidgetChannel {
  static func register(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "taskera/widgets", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: String] ?? [:]
      switch call.method {
      case "save":
        if let key = args["key"] { WidgetStore.defaults?.set(args["value"], forKey: key) }
        result(nil)
      case "get":
        result(args["key"].flatMap { WidgetStore.defaults?.string(forKey: $0) })
      case "reload":
        if #available(macOS 11.0, *) { WidgetCenter.shared.reloadAllTimelines() }
        result(nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
    // A widget button was pressed (WidgetStore.enqueue).
    DistributedNotificationCenter.default().addObserver(
      forName: Notification.Name(WidgetStore.suite), object: nil, queue: .main
    ) { _ in channel.invokeMethod("changed", arguments: nil) }
  }
}
