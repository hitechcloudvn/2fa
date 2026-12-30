import Flutter
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var channel: FlutterMethodChannel?

  /// Lối tắt đã mở ứng dụng từ đầu, chờ phần Dart lấy.
  private var pendingLink: String?

  /// Người dùng chọn một tài khoản khi nhấn giữ biểu tượng ứng dụng.
  func openShortcut(_ item: UIApplicationShortcutItem) {
    let link = "hitechcloud-2fa://copy/\(item.type)"
    if let channel = channel, ready { channel.invokeMethod("link", arguments: link) } else { pendingLink = link }
  }

  /// Phần Dart đã hỏi [pendingLink] một lần, tức là đang nghe kênh.
  private var ready = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "vn.hitechcloud.authenticator/platform",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "takeLink":
        result(self?.pendingLink)
        self?.pendingLink = nil
        self?.ready = true
      case "setQuick":
        let args = call.arguments as? [String: Any]
        let ids = args?["ids"] as? [String] ?? [], titles = args?["titles"] as? [String] ?? []
        UIApplication.shared.shortcutItems = zip(ids, titles).prefix(4).map {
          UIApplicationShortcutItem(
            type: $0, localizedTitle: $1, localizedSubtitle: nil,
            icon: UIApplicationShortcutIcon(systemImageName: "key"), userInfo: nil)
        }
        result(nil)
      case "copySecret":
        let args = call.arguments as? [String: Any]
        // localOnly: không đẩy sang máy Mac hay iPad khác qua Universal Clipboard.
        var options: [UIPasteboard.OptionsKey: Any] = [.localOnly: true]
        if let seconds = args?["seconds"] as? Int, seconds > 0 {
          options[.expirationDate] = Date().addingTimeInterval(TimeInterval(seconds))
        }
        UIPasteboard.general.setItems(
          [[UTType.utf8PlainText.identifier: args?["text"] as? String ?? ""]], options: options)
        result(nil)
      case "excludeFromBackup":
        do {
          var url = URL(fileURLWithPath: call.arguments as? String ?? "")
          var values = URLResourceValues()
          values.isExcludedFromBackup = true
          try url.setResourceValues(values)
          result(nil)
        } catch {
          result(FlutterError(code: "backup", message: error.localizedDescription, details: nil))
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
  }
}
