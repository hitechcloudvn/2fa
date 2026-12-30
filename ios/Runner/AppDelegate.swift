import Flutter
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var channel: FlutterMethodChannel?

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
    channel.setMethodCallHandler { call, result in
      switch call.method {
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
