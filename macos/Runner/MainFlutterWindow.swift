import Carbon.HIToolbox
import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var channel: FlutterMethodChannel?
  private var statusItem: NSStatusItem?
  private var titles = ["", "", ""]
  private var quick: [(id: String, title: String)] = []
  private var hotKey: EventHotKeyRef?
  private var handlerReady = false

  /// Có biểu tượng trên thanh menu: ứng dụng vẫn chạy khi đã đóng cửa sổ.
  var keepsRunning: Bool { statusItem != nil }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    // Đóng rồi còn mở lại được từ thanh menu và Dock.
    self.isReleasedWhenClosed = false
    // Nhớ chỗ và cỡ cửa sổ của lần dùng trước.
    self.setFrameAutosaveName("main")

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
      case "setQuick":
        let ids = args?["ids"] as? [String] ?? [], names = args?["titles"] as? [String] ?? []
        self?.quick = zip(ids, names).map { (id: $0, title: $1) }
        self?.buildMenu()
        result(nil)
      case "keepFolder":
        self?.keepFolder(call.arguments as? String ?? "")
        result(nil)
      case "notice":
        self?.flashDone()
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
    openKeptFolders()

    let system = DistributedNotificationCenter.default()
    system.addObserver(
      self, selector: #selector(away), name: Notification.Name("com.apple.screenIsLocked"), object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(away), name: NSWorkspace.willSleepNotification, object: nil)

    super.awakeFromNib()
  }

  /// Hộp cát chỉ cho vào thư mục người dùng chọn tới khi tắt ứng dụng. Dấu trang này giữ quyền đó cho lần sau.
  private func keepFolder(_ path: String) {
    guard let mark = try? URL(fileURLWithPath: path, isDirectory: true).bookmarkData(options: .withSecurityScope) else { return }
    var all = UserDefaults.standard.dictionary(forKey: "folders") ?? [:]
    all[path] = mark
    UserDefaults.standard.set(all, forKey: "folders")
  }

  /// Mở lại quyền trước khi phần Dart chạy. Quyền giữ tới khi tắt ứng dụng.
  private func openKeptFolders() {
    for case let mark as Data in (UserDefaults.standard.dictionary(forKey: "folders") ?? [:]).values {
      var stale = false
      let url = try? URL(resolvingBookmarkData: mark, options: .withSecurityScope, bookmarkDataIsStale: &stale)
      _ = url?.startAccessingSecurityScopedResource()
    }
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
      setHotKey(false)
      if !isVisible && !isMiniaturized { present() }
      return
    }
    let item = statusItem ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(systemSymbolName: "lock.shield", accessibilityDescription: "HiTechCloud 2FA")
    statusItem = item
    self.titles = titles
    buildMenu()
    setHotKey(true)
  }

  private func buildMenu() {
    guard let item = statusItem else { return }
    let menu = NSMenu()
    for account in quick {
      let entry = menu.addItem(withTitle: account.title, action: #selector(copyQuick(_:)), keyEquivalent: "")
      entry.target = self
      entry.representedObject = account.id
    }
    if !quick.isEmpty { menu.addItem(.separator()) }
    menu.addItem(withTitle: titles[0], action: #selector(present), keyEquivalent: "").target = self
    menu.addItem(withTitle: titles[1], action: #selector(lockNow), keyEquivalent: "").target = self
    menu.addItem(.separator())
    menu.addItem(withTitle: titles[2], action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
    item.menu = menu
  }

  @objc private func copyQuick(_ sender: NSMenuItem) {
    if let id = sender.representedObject as? String { channel?.invokeMethod("copy", arguments: id) }
  }

  /// Không có cửa sổ nào để báo, nên đổi biểu tượng trong giây lát.
  private func flashDone() {
    let old = statusItem?.button?.image
    statusItem?.button?.image = NSImage(systemSymbolName: "checkmark.circle", accessibilityDescription: titles[0])
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.statusItem?.button?.image = old }
  }

  /// ⌥⌘2 mở cửa sổ từ bất cứ đâu. Cách này của Carbon không cần xin quyền Trợ năng.
  private func setHotKey(_ on: Bool) {
    if !on {
      if let key = hotKey { UnregisterEventHotKey(key) }
      hotKey = nil
      return
    }
    guard hotKey == nil else { return }
    if !handlerReady {
      var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
      let me = Unmanaged.passUnretained(self).toOpaque()
      let status = InstallEventHandler(
        GetApplicationEventTarget(),
        { _, _, data in
          guard let data = data else { return OSStatus(eventNotHandledErr) }
          let window = Unmanaged<MainFlutterWindow>.fromOpaque(data).takeUnretainedValue()
          window.present()
          window.channel?.invokeMethod("search", arguments: "")
          return noErr
        }, 1, &type, me, nil)
      handlerReady = status == noErr
    }
    // Ứng dụng khác đã giữ phím này thì thôi, vẫn còn biểu tượng trên thanh menu.
    RegisterEventHotKey(
      UInt32(kVK_ANSI_2), UInt32(cmdKey | optionKey), EventHotKeyID(signature: 0x4854_4346, id: 1),
      GetApplicationEventTarget(), 0, &hotKey)
  }
}
