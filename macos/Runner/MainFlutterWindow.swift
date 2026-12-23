import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // Compact Winamp-style stage: three stacked panels scale to fit.
    self.setContentSize(NSSize(width: 440, height: 690))
    self.minSize = NSSize(width: 320, height: 440)
    self.title = "amplayer"
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
