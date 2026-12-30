import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var channel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let channel = FlutterMethodChannel(
      name: "vn.hitechcloud.authenticator/platform",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "copySecret" else { return result(FlutterMethodNotImplemented) }
      let text = (call.arguments as? [String: Any])?["text"] as? String ?? ""
      let board = NSPasteboard.general
      // currentHostOnly: không đẩy sang thiết bị khác. ConcealedType: quy ước để các ứng dụng lưu
      // lịch sử bộ nhớ tạm bỏ qua nội dung này (nspasteboard.org).
      board.prepareForNewContents(with: .currentHostOnly)
      board.setString(text, forType: .string)
      board.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
      result(nil)
    }
    self.channel = channel

    super.awakeFromNib()
  }
}
