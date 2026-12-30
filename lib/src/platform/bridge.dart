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

/// Kênh gọi mã gốc tự viết. Android chỉ dùng [setSecure]; HarmonyOS dùng tất cả vì phần lớn
/// plugin Flutter chưa có bản cho hệ điều hành này (xem `ohos/`).
class Bridge {
  static const _channel = MethodChannel('vn.hitechcloud.authenticator/platform');

  /// Chặn chụp màn hình và che nội dung ở danh sách ứng dụng gần đây.
  static Future<void> setSecure(bool on) async {
    if (Platform.isAndroid || isOhos) await _channel.invokeMethod('setSecure', on);
  }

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
