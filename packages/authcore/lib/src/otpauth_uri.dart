import 'dart:convert';
import 'dart:typed_data';

import 'account.dart';
import 'base32.dart';
import 'messages.dart';
import 'otp.dart';

/// Đọc `otpauth://`, `steam://` và `motp://`.
Account parseOtpAuth(String text) {
  text = text.trim();
  if (text.toLowerCase().startsWith('motp://')) {
    // `motp://nhà cung cấp:tài khoản` trông như máy chủ kèm cổng nên không dùng Uri.parse được.
    final [label, ...rest] = text.substring(7).split('?');
    final colon = label.indexOf(':');
    final secret = RegExp('(?:^|&)secret=([0-9a-fA-F]+)').firstMatch(rest.join('?'))?[1];
    if (secret == null) throw FormatException(tr('Thiếu khoá bí mật', 'The secret key is missing'));
    return Account(
        issuer: _decode(colon < 0 ? label : label.substring(0, colon)),
        name: colon < 0 ? '' : _decode(label.substring(colon + 1)),
        secret: hexDecode(secret),
        pin: _decode(RegExp('(?:^|&)pin=([^&]*)').firstMatch(rest.join('?'))?[1] ?? ''),
        type: OtpType.motp);
  }
  final uri = Uri.tryParse(text);
  if (uri == null) throw FormatException(tr('Không phải địa chỉ hợp lệ', 'Not a valid address'));
  if (uri.scheme == 'steam') {
    // Uri.host tự chuyển về chữ thường, Base32 không phân biệt hoa thường nên vẫn đúng.
    return Account(
        issuer: 'Steam', name: '', secret: _secret(uri.host), type: OtpType.steam);
  }
  if (uri.scheme != 'otpauth') {
    throw FormatException(tr('Không phải mã xác thực hai lớp: {0}', 'Not a two-factor code: {0}', [uri.scheme]));
  }
  final q = {for (final e in _query(uri).entries) e.key.toLowerCase(): e.value};
  var type = switch (uri.host.toLowerCase()) {
    'totp' => OtpType.totp,
    'hotp' => OtpType.hotp,
    'steam' => OtpType.steam,
    'yaotp' => OtpType.yandex,
    final t => throw FormatException(tr('Loại mã không được hỗ trợ: {0}', 'Unsupported code type: {0}', [t])),
  };
  // Dấu hai chấm để trần mới là chỗ ngăn, dấu đã mã hoá có thể thuộc về tên. Chỉ khi không có dấu trần nào mới tách
  // ở dấu đã mã hoá, vì nhiều dịch vụ mã hoá cả nhãn.
  final path = uri.path.startsWith('/') ? uri.path.substring(1) : uri.path;
  final label = path.contains(':') ? path : _decode(path), colon = label.indexOf(':');
  String part(String s) => (path.contains(':') ? _decode(s) : s).trim();
  final prefix = colon < 0 ? '' : part(label.substring(0, colon)), name = part(label.substring(colon + 1));
  final issuer = (q['issuer'] ?? '').trim();
  final algorithm = OtpAlgorithm.tryParse(q['algorithm'] ?? 'SHA1');
  if (algorithm == null) {
    throw FormatException(tr('Thuật toán không được hỗ trợ: {0}', 'Unsupported algorithm: {0}', [q['algorithm']]));
  }
  if (q['encoder']?.toLowerCase() == 'steam') type = OtpType.steam;
  return Account(
    issuer: issuer.isNotEmpty ? issuer : prefix,
    name: name,
    secret: _secret(q['secret'] ?? ''),
    type: type,
    algorithm: algorithm,
    digits: checkDigits(_int(q['digits'], 6)),
    // HOTP không có chu kỳ, vài nơi ghi 0.
    period: type == OtpType.hotp ? 30 : checkPeriod(_int(q['period'], 30)),
    counter: _int(q['counter'], 0),
    // Aegis ghi PIN của Yandex ở dạng Base32.
    pin: type == OtpType.yandex ? utf8.decode(base32Decode(q['pin'] ?? ''), allowMalformed: true) : '',
  );
}

int _int(String? s, int fallback) {
  if (s == null || s.trim().isEmpty) return fallback;
  final n = int.tryParse(s.trim());
  return n != null && n >= 0 ? n : throw FormatException(tr('Không phải số: {0}', 'Not a number: {0}', [s]));
}

Uint8List _secret(String s) {
  final bytes = base32Decode(s);
  if (bytes.isEmpty) throw FormatException(tr('Thiếu khoá bí mật', 'The secret key is missing'));
  return bytes;
}

String _decode(String s) {
  try {
    return Uri.decodeComponent(s);
  } on Object {
    return s; // Dấu % không theo chuẩn, hoặc không phải UTF-8.
  }
}

/// `Uri.queryParameters` đổi `+` thành khoảng trắng và ném lỗi khi gặp `%` lẻ, nên tự tách.
Map<String, String> _query(Uri uri) => {
      for (final part in uri.query.split('&'))
        if (part.contains('='))
          part.substring(0, part.indexOf('=')): _decode(part.substring(part.indexOf('=') + 1)),
    };

/// Tạo địa chỉ `otpauth://` mà các ứng dụng khác đọc được.
String toOtpAuth(Account a) {
  if (a.type == OtpType.motp) {
    return 'motp://${Uri.encodeComponent(a.issuer)}:${Uri.encodeComponent(a.name)}?secret=${hexEncode(a.secret)}'
        '${a.pin.isEmpty ? '' : '&pin=${Uri.encodeComponent(a.pin)}'}';
  }
  final label = a.issuer.isEmpty
      ? Uri.encodeComponent(a.name)
      : '${Uri.encodeComponent(a.issuer)}:${Uri.encodeComponent(a.name)}';
  final q = <String, String>{
    'secret': base32Encode(a.secret),
    if (a.issuer.isNotEmpty) 'issuer': a.issuer,
    if (a.type == OtpType.steam) 'encoder': 'steam',
    if (a.type == OtpType.yandex) 'pin': base32Encode(utf8.encode(a.pin)),
    if (a.algorithm != OtpAlgorithm.sha1) 'algorithm': a.algorithm.label,
    if (a.digits != 6) 'digits': '${a.digits}',
    if (a.type == OtpType.hotp) 'counter': '${a.counter}',
    if (a.type != OtpType.hotp && a.period != 30) 'period': '${a.period}',
  };
  final query = q.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
  return 'otpauth://${switch (a.type) { OtpType.hotp => 'hotp', OtpType.yandex => 'yaotp', _ => 'totp' }}/$label?$query';
}
