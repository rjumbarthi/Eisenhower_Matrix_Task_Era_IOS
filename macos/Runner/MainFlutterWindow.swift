import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    // One surface up to the window's edge: no separate grey title bar.
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden
    self.styleMask.insert(.fullSizeContentView)
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    AppleCalendar.register(flutterViewController.engine.binaryMessenger)
    AppleNotes.register(flutterViewController.engine.binaryMessenger)
    WidgetChannel.register(flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}
