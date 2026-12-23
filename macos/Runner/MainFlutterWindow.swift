import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    self.setContentSize(NSSize(width: 1180, height: 760))
    self.contentMinSize = NSSize(width: 400, height: 560)
    self.center()
    self.setFrameAutosaveName("KodaMainWindow")

    // Let the title bar blend into the app.
    self.titleVisibility = .hidden
    self.titlebarAppearsTransparent = true
    self.appearance = NSAppearance(named: .darkAqua)
    self.backgroundColor = NSColor(srgbRed: 0x14 / 255, green: 0x22 / 255, blue: 0x25 / 255, alpha: 1)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }

  // Hide instead of closing, so that the Dock icon can bring the window back.
  override func close() {
    orderOut(nil)
  }
}
