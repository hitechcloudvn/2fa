import Flutter
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var channel: FlutterMethodChannel?

  /// Lối tắt đã mở ứng dụng từ đầu, chờ phần Dart lấy.
  private var pendingLink: String?

  private var accounts: [UIApplicationShortcutItem] = []
  private var actions: [UIApplicationShortcutItem] = []

  /// iOS chỉ hiện bốn mục: tối đa ba tài khoản, còn lại là các việc hay làm.
  private func showShortcuts() {
    UIApplication.shared.shortcutItems = Array((accounts.prefix(3) + actions).prefix(4))
  }

  private static let scheme = "hitechcloud-2fa://"

  /// Người dùng chọn một mục khi nhấn giữ biểu tượng ứng dụng.
  func openShortcut(_ item: UIApplicationShortcutItem) {
    let link = item.type.hasPrefix(Self.scheme) ? item.type : "\(Self.scheme)copy/\(item.type)"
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
        self?.accounts = zip(ids, titles).map {
          UIApplicationShortcutItem(
            type: $0, localizedTitle: $1, localizedSubtitle: nil,
            icon: UIApplicationShortcutIcon(systemImageName: "key"), userInfo: nil)
        }
        self?.showShortcuts()
        result(nil)
      case "setActions":
        self?.actions = (call.arguments as? [[String: String]] ?? []).map {
          UIApplicationShortcutItem(
            type: $0["link"] ?? "", localizedTitle: $0["title"] ?? "", localizedSubtitle: nil,
            icon: UIApplicationShortcutIcon(systemImageName: $0["icon"] ?? "key"), userInfo: nil)
        }
        self?.showShortcuts()
        result(nil)
      case "appIcon":
        // Tên trong Assets.xcassets là AppIcon-Night, phần Dart gọi là night.
        result((UIApplication.shared.alternateIconName ?? "").replacingOccurrences(of: "AppIcon-", with: "").lowercased())
      case "setAppIcon":
        let name = call.arguments as? String ?? ""
        UIApplication.shared.setAlternateIconName(name.isEmpty ? nil : "AppIcon-\(name.capitalized)") { error in
          DispatchQueue.main.async {
            if let error = error {
              result(FlutterError(code: "icon", message: error.localizedDescription, details: nil))
            } else {
              result(nil)
            }
          }
        }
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
