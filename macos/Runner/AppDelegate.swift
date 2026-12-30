import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    // Đang có biểu tượng trên thanh menu thì đóng cửa sổ chỉ là ẩn đi.
    return !((mainFlutterWindow as? MainFlutterWindow)?.keepsRunning ?? false)
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag { (mainFlutterWindow as? MainFlutterWindow)?.present() }
    return true
  }

  /// Nhấn giữ hoặc bấm chuột phải vào biểu tượng trên Dock.
  override func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
    return (mainFlutterWindow as? MainFlutterWindow)?.dockMenu()
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
