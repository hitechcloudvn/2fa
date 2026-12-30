import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var channel: FlutterMethodChannel?
  private var statusItem: NSStatusItem?

  /// Có biểu tượng trên thanh menu: ứng dụng vẫn chạy khi đã đóng cửa sổ.
  var keepsRunning: Bool { statusItem != nil }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    // Đóng rồi còn mở lại được từ thanh menu và Dock.
    self.isReleasedWhenClosed = false

    RegisterGeneratedPlugins(registry: flutterViewController)

    let channel = FlutterMethodChannel(
      name: "vn.hitechcloud.authenticator/platform",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "copySecret":
        let text = args?["text"] as? String ?? ""
        let board = NSPasteboard.general
        // currentHostOnly: không đẩy sang thiết bị khác. ConcealedType: quy ước để các ứng dụng lưu
        // lịch sử bộ nhớ tạm bỏ qua nội dung này (nspasteboard.org).
        board.prepareForNewContents(with: .currentHostOnly)
        board.setString(text, forType: .string)
        board.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        result(nil)
      case "setTray":
        self?.setStatusItem(
          args?["on"] as? Bool ?? false,
          titles: ["show", "lock", "quit"].map { args?[$0] as? String ?? "" })
        result(nil)
      case "showWindow":
        self?.present()
        result(nil)
      case "minimize":
        NSApp.hide(nil)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel

    let system = DistributedNotificationCenter.default()
    system.addObserver(
      self, selector: #selector(away), name: Notification.Name("com.apple.screenIsLocked"), object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(away), name: NSWorkspace.willSleepNotification, object: nil)

    super.awakeFromNib()
  }

  @objc func present() {
    NSApp.activate(ignoringOtherApps: true)
    makeKeyAndOrderFront(nil)
  }

  @objc private func away() { channel?.invokeMethod("away", arguments: "") }
  @objc private func lockNow() { channel?.invokeMethod("lock", arguments: "") }

  private func setStatusItem(_ on: Bool, titles: [String]) {
    guard on else {
      if let item = statusItem { NSStatusBar.system.removeStatusItem(item) }
      statusItem = nil
      if !isVisible && !isMiniaturized { present() }
      return
    }
    let item = statusItem ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(systemSymbolName: "lock.shield", accessibilityDescription: "HiTechCloud 2FA")
    let menu = NSMenu()
    menu.addItem(withTitle: titles[0], action: #selector(present), keyEquivalent: "").target = self
    menu.addItem(withTitle: titles[1], action: #selector(lockNow), keyEquivalent: "").target = self
    menu.addItem(.separator())
    menu.addItem(withTitle: titles[2], action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
    item.menu = menu
    statusItem = item
  }
}
