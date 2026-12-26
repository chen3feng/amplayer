import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // Compact Winamp-style stage: three stacked panels scale to fit.
    self.setContentSize(NSSize(width: 440, height: 654))
    self.minSize = NSSize(width: 320, height: 200)
    // The Flutter stage locks the content aspect ratio; fullscreen would
    // letterbox it, so keep the window out of fullscreen spaces.
    self.collectionBehavior.remove(.fullScreenPrimary)
    self.title = "amplayer"
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
