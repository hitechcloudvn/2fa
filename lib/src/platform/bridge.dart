import 'dart:io';

import 'package:flutter/services.dart';

/// HarmonyOS NEXT chạy bằng nhánh Flutter-OH, ở đó `Platform.operatingSystem` là `ohos`.
final isOhos = Platform.operatingSystem == 'ohos';
final isMobile = Platform.isAndroid || Platform.isIOS || isOhos;
final isDesktop = !isMobile;

/// Phím bổ trợ của phím tắt: Cmd trên máy Mac, Ctrl ở nơi khác.
final useMeta = Platform.isMacOS;

/// Máy có camera mà ứng dụng quét trực tiếp được.
final canScanCamera = isMobile || Platform.isMacOS;

/// Kênh gọi mã gốc tự viết. HarmonyOS dùng gần hết vì phần lớn plugin Flutter chưa có bản cho hệ
/// điều hành này (xem `ohos/`); các hệ khác chỉ dùng [setSecure], [copySecret], [excludeFromBackup].
class Bridge {
  static const _channel = MethodChannel('vn.hitechcloud.authenticator/platform');

  /// Chặn chụp màn hình và che nội dung ở danh sách ứng dụng gần đây.
  static Future<void> setSecure(bool on) async {
    if (Platform.isAndroid || isOhos) await _channel.invokeMethod('setSecure', on);
  }

  /// Chép [text] và báo hệ điều hành đây là dữ liệu nhạy cảm: không hiện nội dung, không lưu vào lịch
  /// sử, không đồng bộ sang máy khác. iOS tự xoá sau [seconds] giây kể cả khi ứng dụng đang ngủ.
  static Future<void> copySecret(String text, int seconds) async {
    if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS || Platform.isWindows) {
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

  /// Đưa ứng dụng xuống nền, trở lại ứng dụng trước đó. Chỉ có trên Android.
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
}
