import Flutter
import UIKit
import flutter_local_notifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Notification buttons tapped in the background (habit/task Done) run in a
    // headless engine - register plugins there so shared_preferences works.
    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    AppleCalendar.register(engineBridge.applicationRegistrar.messenger())
    AppleNotes.register(engineBridge.applicationRegistrar.messenger())
    FlutterMethodChannel(
      name: "taskera/env", binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      guard call.method == "isTestFlight" else { return result(FlutterMethodNotImplemented) }
      result(Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt")
    }
    FlutterMethodChannel(
      name: "taskera/live_matrix", binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      guard #available(iOS 16.2, *) else {
        if call.method == "start" {
          result(FlutterError(code: "unsupported", message: "Live Matrix needs iOS 16.2.", details: nil))
        } else {
          result(call.method == "isOn" ? false : nil)
        }
        return
      }
      Task { @MainActor in
        do {
          switch call.method {
          case "isOn": result(LiveMatrix.isOn)
          case "start": try await LiveMatrix.start(); result(nil)
          case "stop": await LiveMatrix.stop(); result(nil)
          case "refresh": await LiveMatrix.refresh(); result(nil)
          default: result(FlutterMethodNotImplemented)
          }
        } catch {
          result(FlutterError(code: "refused", message: error.localizedDescription, details: nil))
        }
      }
    }
  }
}
