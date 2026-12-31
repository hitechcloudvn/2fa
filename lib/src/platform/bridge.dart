import 'dart:io';

import 'package:flutter/services.dart';

import 'linux_autostart.dart';

/// HarmonyOS NEXT chạy bằng nhánh Flutter-OH, ở đó `Platform.operatingSystem` là `ohos`.
final isOhos = Platform.operatingSystem == 'ohos';
final isMobile = Platform.isAndroid || Platform.isIOS || isOhos;
final isDesktop = !isMobile;

/// Chạy nền được: biểu tượng ở khay của Windows và Linux, hoặc trên thanh menu của Mac.
final hasTray = Platform.isWindows || Platform.isMacOS || Platform.isLinux;

/// Có phím tắt mở ứng dụng từ bất cứ đâu. Linux thì tự đặt trong cài đặt bàn phím của máy.
final hasGlobalKey = Platform.isWindows || Platform.isMacOS;

/// Đổi được biểu tượng ứng dụng.
final hasAppIcons = Platform.isAndroid || Platform.isIOS;

/// Đưa được tài khoản hay dùng ra ngoài ứng dụng trên điện thoại.
final hasHomeShortcuts = Platform.isAndroid || Platform.isIOS;

/// Phím bổ trợ của phím tắt: Cmd trên máy Mac, Ctrl ở nơi khác.
final useMeta = Platform.isMacOS;

/// Máy có camera mà ứng dụng quét trực tiếp được.
final canScanCamera = isMobile || Platform.isMacOS;

/// Kênh gọi mã gốc tự viết. HarmonyOS dùng gần hết vì phần lớn plugin Flutter chưa có bản cho hệ
/// điều hành này (xem `ohos/`); các hệ khác chỉ dùng [setSecure], [copySecret], [excludeFromBackup] và phần cho máy tính ở cuối.
class Bridge {
  static const _channel = MethodChannel('vn.hitechcloud.authenticator/platform');

  /// Chặn chụp màn hình và che nội dung ở danh sách ứng dụng gần đây.
  static Future<void> setSecure(bool on) async {
    if (Platform.isAndroid || isOhos) await _channel.invokeMethod('setSecure', on);
  }

  /// Chép [text] và báo hệ điều hành đây là dữ liệu nhạy cảm: không hiện nội dung, không lưu vào lịch
  /// sử, không đồng bộ sang máy khác. iOS tự xoá sau [seconds] giây kể cả khi ứng dụng đang ngủ.
  static Future<void> copySecret(String text, int seconds) async {
    if (Platform.isAndroid || Platform.isIOS || isDesktop) {
      try {
        return await _channel.invokeMethod('copySecret', {'text': text, 'seconds': seconds});
      } on PlatformException {
        // Bộ nhớ tạm đang bị ứng dụng khác giữ: thử cách thường.
      } on MissingPluginException {
        // Môi trường kiểm thử không có phần mã gốc.
      }
    }
    await Clipboard.setData(ClipboardData(text: text));
  }

  /// Đưa ứng dụng xuống nền, trở lại ứng dụng trước đó. Android và máy tính.
  static Future<void> minimize() => _channel.invokeMethod('minimize');

  static Future<void> excludeFromBackup(String path) => _channel.invokeMethod('excludeFromBackup', path);

  static Future<String> filesDir() async => (await _channel.invokeMethod<String>('filesDir'))!;
  static Future<String?> keyRead() => _channel.invokeMethod('keyRead');
  static Future<void> keyWrite(String value) => _channel.invokeMethod('keyWrite', value);
  static Future<void> keyDelete() => _channel.invokeMethod('keyDelete');
  static Future<bool> canAuthenticate() async =>
      await _channel.invokeMethod<bool>('canAuthenticate') ?? false;
  static Future<bool> authenticate(String reason) async =>
      await _channel.invokeMethod<bool>('authenticate', reason) ?? false;
  static Future<String?> scan() => _channel.invokeMethod('scan');
  static Future<Uint8List?> pickFile({bool image = false}) =>
      _channel.invokeMethod('pickFile', image);
  static Future<bool> saveFile(String name, Uint8List bytes) async =>
      await _channel.invokeMethod<bool>('saveFile', {'name': name, 'bytes': bytes}) ?? false;
  static Future<void> openUrl(String url) => _channel.invokeMethod('openUrl', url);

  /// Tài khoản lấy mã nhanh ở khay của máy tính, hoặc trên màn hình chính của điện thoại.
  static Future<void> setQuick(List<({String id, String title})> items) => _quiet('setQuick', {
        'ids': [for (final x in items) x.id],
        'titles': [for (final x in items) x.title],
      });

  /// Ảnh vừa được chia sẻ sang từ ứng dụng khác, chỉ có trên Android. Lấy ra là mất.
  static Future<Uint8List?> takeShared() => _channel.invokeMethod<Uint8List>('takeShared');

  /// Lối tắt đã mở ứng dụng, chỉ có trên iOS. Lấy ra là mất.
  static Future<String?> takeLink() => _channel.invokeMethod<String>('takeLink');

  /// Nghe phần gốc: `search` (phím tắt toàn máy), `lock` (bảng chọn ở khay), `away` (máy bị khoá hoặc ngủ),
  /// `link` kèm địa chỉ mở từ ứng dụng khác, `copy` kèm mã số của tài khoản chọn ở khay, `shared` là có ảnh mới.
  static void listen(void Function(String event, String text) on) =>
      _channel.setMethodCallHandler((c) async => on(c.method, c.arguments as String? ?? ''));

  // Phần dưới đây chỉ có trên máy tính có [hasTray].

  /// Báo ngắn ở khay, khi không có cửa sổ nào để hiện.
  static Future<void> notice(String text) => _quiet('notice', text);

  /// Có khay thì đóng cửa sổ chỉ là ẩn đi. Các chuỗi là chữ trong bảng chọn ở khay, và khi bấm chuột phải vào biểu
  /// tượng ở thanh tác vụ của Windows hoặc Dock của Mac.
  static Future<void> setTray(bool on, {required String show, required String scan, required String password, required String lock, required String quit}) =>
      _quiet('setTray', {'on': on, 'show': show, 'scan': scan, 'password': password, 'lock': lock, 'quit': quit});
  static Future<void> showWindow() => _quiet('showWindow');
  static Future<void> quit() => _channel.invokeMethod('quit');

  /// macOS chỉ cho ứng dụng vào thư mục người dùng đã chọn tới khi tắt. Gọi ngay sau khi chọn để lần sau vẫn vào được.
  static Future<void> keepFolder(String path) async {
    if (Platform.isMacOS) await _quiet('keepFolder', path);
  }

  /// Ảnh của mọi màn hình, trừ cửa sổ ứng dụng. Null khi không chụp được. Ném [PlatformException] khi hệ điều
  /// hành hoặc người dùng không cho chụp.
  static Future<Uint8List?> captureScreen() async {
    final b = await _channel.invokeMethod<Uint8List>('captureScreen');
    return b == null || b.isEmpty ? null : b;
  }

  /// Khởi động cùng máy. Null là hệ điều hành này không làm được, ví dụ macOS 12.
  static Future<bool?> autostart() async => Platform.isLinux ? LinuxAutostart().on : _channel.invokeMethod<bool>('autostart');
  static Future<bool> setAutostart(bool on) async =>
      Platform.isLinux ? LinuxAutostart().set(on) : await _channel.invokeMethod<bool>('setAutostart', on) ?? false;

  // Phần dưới đây chỉ có trên điện thoại.

  /// Việc hay làm khi nhấn giữ biểu tượng, chỉ có trên iOS. Android khai sẵn ở res/xml/shortcuts.xml.
  static Future<void> setActions(List<({String link, String title, String icon})> items) async {
    if (Platform.isIOS) {
      await _quiet('setActions', [for (final x in items) {'link': x.link, 'title': x.title, 'icon': x.icon}]);
    }
  }

  /// Tên biểu tượng ứng dụng đang dùng, xem `appIcons`. Chuỗi rỗng là biểu tượng gốc.
  static Future<String> appIcon() async => await _channel.invokeMethod<String>('appIcon') ?? '';
  static Future<void> setAppIcon(String name) => _channel.invokeMethod('setAppIcon', name);

  /// Tên họ gói khi chạy từ Microsoft Store, rỗng với bản cài thường. Chỉ có trên Windows.
  static Future<String> packageFamily() async => await _channel.invokeMethod<String>('packageFamily') ?? '';

  static Future<void> _quiet(String method, [Object? args]) async {
    if (!hasTray && !hasHomeShortcuts) return;
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // Môi trường kiểm thử không có phần mã gốc.
    }
  }
}
