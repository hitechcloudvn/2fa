import Carbon.HIToolbox
import Cocoa
import FlutterMacOS
import ScreenCaptureKit
import ServiceManagement

class MainFlutterWindow: NSWindow {
  private var channel: FlutterMethodChannel?
  private var statusItem: NSStatusItem?
  /// Chữ trong bảng chọn: mở, quét màn hình, khoá, thoát.
  private var titles = ["", "", "", ""]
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
          titles: ["show", "scan", "lock", "quit"].map { args?[$0] as? String ?? "" })
        result(nil)
      case "setQuick":
        let ids = args?["ids"] as? [String] ?? [], names = args?["titles"] as? [String] ?? []
        self?.quick = zip(ids, names).map { (id: $0, title: $1) }
        self?.buildMenu()
        result(nil)
      case "captureScreen":
        self?.captureScreen(result)
      case "autostart":
        // macOS 12 không có cách này, phần Dart sẽ giấu công tắc đi.
        if #available(macOS 13.0, *) { result(SMAppService.mainApp.status == .enabled) } else { result(nil) }
      case "setAutostart":
        guard #available(macOS 13.0, *) else { return result(false) }
        do {
          if call.arguments as? Bool ?? false {
            try SMAppService.mainApp.register()
          } else {
            try SMAppService.mainApp.unregister()
          }
          result(true)
        } catch {
          result(false)
        }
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

    NotificationCenter.default.addObserver(
      self, selector: #selector(launched), name: NSApplication.didFinishLaunchingNotification, object: nil)

    super.awakeFromNib()
  }

  /// Khởi động cùng máy thì nằm sẵn trên thanh menu, không bật cửa sổ.
  @objc private func launched() {
    let event = NSAppleEventManager.shared().currentAppleEvent
    if event?.eventID == kAEOpenApplication,
      event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    {
      orderOut(nil)
    }
  }

  /// Ảnh PNG của mọi màn hình, không có cửa sổ của ứng dụng. Lần đầu macOS hỏi người dùng có cho xem màn hình không.
  private func captureScreen(_ result: @escaping FlutterResult) {
    guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
      return result(FlutterError(code: "denied", message: "Screen recording is not allowed", details: nil))
    }
    guard #available(macOS 14.0, *) else {
      let image =
        isVisible
        ? CGWindowListCreateImage(.infinite, .optionOnScreenBelowWindow, CGWindowID(windowNumber), .bestResolution)
        : CGWindowListCreateImage(.infinite, .optionOnScreenOnly, kCGNullWindowID, .bestResolution)
      return result(Self.png([image].compactMap { $0 }))
    }
    Task { @MainActor in
      do {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let own = content.applications.filter { $0.processID == getpid() }
        var images: [CGImage] = []
        for display in content.displays {
          let filter = SCContentFilter(display: display, excludingApplications: own, exceptingWindows: [])
          let setup = SCStreamConfiguration()
          setup.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
          setup.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
          setup.showsCursor = false
          images.append(try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: setup))
        }
        result(Self.png(images))
      } catch {
        result(FlutterError(code: "denied", message: error.localizedDescription, details: nil))
      }
    }
  }

  /// Xếp các màn hình thành một ảnh, từ trên xuống. Nil khi không có gì.
  private static func png(_ images: [CGImage]) -> FlutterStandardTypedData? {
    let width = images.map { $0.width }.max() ?? 0, height = images.reduce(0) { $0 + $1.height }
    guard
      let canvas = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { return nil }
    var y = 0
    for image in images {
      canvas.draw(image, in: CGRect(x: 0, y: y, width: image.width, height: image.height))
      y += image.height
    }
    guard let whole = canvas.makeImage(),
      let data = NSBitmapImageRep(cgImage: whole).representation(using: .png, properties: [:])
    else { return nil }
    return FlutterStandardTypedData(bytes: data)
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
  @objc private func scanScreen() {
    present()
    channel?.invokeMethod("link", arguments: "hitechcloud-2fa://screen")
  }

  private func setStatusItem(_ on: Bool, titles: [String]) {
    self.titles = titles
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
    buildMenu()
    setHotKey(true)
  }

  private func buildMenu() {
    guard let item = statusItem else { return }
    let menu = quickMenu()
    menu.insertItem(withTitle: titles[0], action: #selector(present), keyEquivalent: "", at: quick.isEmpty ? 0 : quick.count + 1).target = self
    menu.addItem(.separator())
    menu.addItem(withTitle: titles[3], action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
    item.menu = menu
  }

  /// macOS tự thêm các mục mở và thoát.
  func dockMenu() -> NSMenu? { titles[1].isEmpty ? nil : quickMenu() }

  private func quickMenu() -> NSMenu {
    let menu = NSMenu()
    for account in quick {
      let entry = menu.addItem(withTitle: account.title, action: #selector(copyQuick(_:)), keyEquivalent: "")
      entry.target = self
      entry.representedObject = account.id
    }
    if !quick.isEmpty { menu.addItem(.separator()) }
    menu.addItem(withTitle: titles[1], action: #selector(scanScreen), keyEquivalent: "").target = self
    menu.addItem(withTitle: titles[2], action: #selector(lockNow), keyEquivalent: "").target = self
    return menu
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
