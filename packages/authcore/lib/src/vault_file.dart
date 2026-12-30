import 'dart:convert';
import 'dart:typed_data';

import 'account.dart';
import 'envelope.dart';
import 'messages.dart';

/// Nội dung kho trên máy.
class VaultData {
  VaultData({this.accounts = const [], this.local = const {}});
  final List<Account> accounts;

  /// Cấu hình bí mật chỉ của máy này (thông tin đăng nhập đám mây, mật khẩu đồng bộ).
  /// Không bao giờ được xuất hay đồng bộ.
  final Map<String, Object?> local;
}

/// Tệp kho trên máy. Dữ liệu được mã hoá bằng một khoá ngẫu nhiên; khoá đó nằm trong kho khoá
/// của hệ điều hành và/hoặc được bọc bằng mật khẩu của người dùng.
class VaultFile {
  VaultFile._(this.kdf, this.wrappedKey, this._data, this.deviceAuth);

  static const _format = 'hitechcloud-2fa-vault';
  static final _dataAad = utf8.encode('$_format|1|data');
  static final _keyAad = utf8.encode('$_format|1|key');

  /// Null khi không đặt mật khẩu.
  final Kdf? kdf;
  final Uint8List? wrappedKey;
  final Uint8List _data;

  /// Khoá nằm trong máy và chỉ được lấy ra sau khi người dùng xác nhận bằng vân tay, khuôn mặt hoặc
  /// mã PIN. Ghi ở đây, cùng một lần ghi với mật khẩu, để hai thứ không bao giờ lệch nhau.
  final bool deviceAuth;

  bool get hasPassword => wrappedKey != null;

  static Uint8List newKey() => randomBytes(32);

  factory VaultFile.parse(Uint8List bytes) {
    final j = jsonDecode(utf8.decode(bytes)) as Map;
    if (j['format'] != _format || j['version'] != 1) {
      throw FormatException(tr('Tệp kho không hợp lệ hoặc thuộc phiên bản mới hơn', 'The vault file is invalid or from a newer version'));
    }
    final slot = j['password'] as Map?;
    return VaultFile._(
      slot == null ? null : Kdf.fromJson((slot['kdf'] as Map).cast()),
      slot == null ? null : base64.decode(slot['key'] as String),
      base64.decode(j['data'] as String),
      j['deviceAuth'] as bool? ?? false,
    );
  }

  /// Lấy khoá kho từ mật khẩu. Ném [WrongPasswordException] nếu sai.
  Future<Uint8List> unlockWithPassword(String password) async =>
      unseal(await kdf!.derive(password), wrappedKey!, aad: _keyAad);

  Future<VaultData> open(Uint8List key) async {
    final j = jsonDecode(utf8.decode(await unseal(key, _data, aad: _dataAad))) as Map;
    return VaultData(
      accounts: [for (final a in j['accounts'] as List) Account.fromJson((a as Map).cast())],
      local: (j['local'] as Map? ?? const {}).cast(),
    );
  }

  static Future<(Kdf, Uint8List)> wrapKey(Uint8List key, String password) async {
    final kdf = Kdf.fresh();
    return (kdf, await seal(await kdf.derive(password), key, aad: _keyAad));
  }

  static Future<Uint8List> encode(Uint8List key, VaultData data, (Kdf, Uint8List)? password,
      {bool deviceAuth = false}) async {
    final plain = utf8.encode(jsonEncode({
      'accounts': [for (final a in data.accounts) a.toJson(includeUsage: true)],
      'local': data.local,
    }));
    return utf8.encode(jsonEncode({
      'format': _format,
      'version': 1,
      if (deviceAuth) 'deviceAuth': true,
      if (password != null)
        'password': {'kdf': password.$1.toJson(), 'key': base64.encode(password.$2)},
      'data': base64.encode(await seal(key, plain, aad: _dataAad)),
    }));
  }
}
