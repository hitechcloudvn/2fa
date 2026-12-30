import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum NfcStatus { none, off, on }

/// Vì sao chưa đọc hay ghi được thẻ.
enum NfcProblem {
  /// Thẻ trống, hoặc không mang chữ nào.
  empty,

  /// Thẻ đang có nội dung khác, phải hỏi rồi mới ghi đè.
  used,

  /// Thẻ khoá ghi, hoặc không phải loại ghi được.
  locked,
  small,
  failed,
}

class NfcException implements Exception {
  NfcException(this.problem);
  final NfcProblem problem;
}

/// NFC, chỉ có trên Android (Near.kt). iPhone đòi quyền NFC mà chỉ tài khoản nhà phát triển trả phí mới xin được.
class Nfc {
  static const _channel = MethodChannel('vn.hitechcloud.authenticator/near');

  /// Kiểm thử đổi được.
  @visibleForTesting
  static bool supported = Platform.isAndroid;

  /// Máy kia vừa chạm và đọc xong lời mời.
  static VoidCallback? _onTapped;

  static Future<T?> _call<T>(String method, [Object? args]) async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      debugPrint('nfc: $e');
    } on MissingPluginException {
      // Môi trường kiểm thử không có phần mã gốc.
    }
    return null;
  }

  static Future<NfcStatus> status() async => NfcStatus.values.asNameMap()[await _call<String>('state')] ?? NfcStatus.none;

  /// Tên kiểu máy, ví dụ `Pixel 9`.
  static Future<String?> model() => _call('model');
  static Future<void> openSettings() => _call('settings');

  /// Giả làm thẻ mang [uri] tới khi gọi [stopSharing]. False khi máy không làm được hoặc NFC đang tắt.
  static Future<bool> share(String uri, {required VoidCallback onTapped}) async {
    if (!supported) return false;
    _onTapped = onTapped;
    _channel.setMethodCallHandler((c) async {
      if (c.method == 'tapped') _onTapped?.call();
    });
    return await _call<bool>('share', uri) ?? false;
  }

  static Future<void> stopSharing() {
    _onTapped = null;
    return _call('share');
  }

  /// Chờ một thẻ rồi trả về địa chỉ hoặc chữ trên đó. Null khi [stop] được gọi.
  static Future<String?> read() async => _answer(await _call('read'));

  /// Ghi [uri] vào thẻ kế tiếp rồi đọc lại để chắc. False khi [stop] được gọi.
  static Future<bool> write(String uri, {bool replace = false}) async =>
      _answer(await _call('write', {'uri': uri, 'replace': replace})) != null;

  static Future<void> stop() => _call('stop');

  static String? _answer(String? text) {
    if (text == null || !text.startsWith('!')) return text;
    throw NfcException(NfcProblem.values.asNameMap()[text.substring(1)] ?? NfcProblem.failed);
  }
}
