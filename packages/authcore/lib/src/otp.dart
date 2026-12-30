import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;

import 'account.dart';
import 'base32.dart';

enum OtpType { totp, hotp, steam, motp, yandex }

enum OtpAlgorithm {
  sha1('SHA1'),
  sha256('SHA256'),
  sha512('SHA512');

  const OtpAlgorithm(this.label);
  final String label;

  c.Hash get _hash => switch (this) {
        sha1 => c.sha1,
        sha256 => c.sha256,
        sha512 => c.sha512,
      };

  /// Nhận mọi cách viết thường gặp: `SHA1`, `sha-1`, `HmacSHA1`. Trả về null nếu không hỗ trợ.
  static OtpAlgorithm? tryParse(String text) {
    final t = text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '').replaceFirst('HMAC', '');
    for (final a in values) {
      if (a.label == t) return a;
    }
    return null;
  }
}

/// HOTP theo RFC 4226.
String hotp(Uint8List secret, int counter,
        {int digits = 6, OtpAlgorithm algorithm = OtpAlgorithm.sha1}) =>
    (_truncate(secret, counter, algorithm) % _pow10(digits)).toString().padLeft(digits, '0');

int _truncate(Uint8List secret, int counter, OtpAlgorithm algorithm) {
  final msg = Uint8List(8);
  // Chia hai nửa để chạy đúng cả khi biên dịch sang JavaScript.
  ByteData.sublistView(msg)
    ..setUint32(0, counter ~/ 0x100000000)
    ..setUint32(4, counter % 0x100000000);
  final h = c.Hmac(algorithm._hash, secret).convert(msg).bytes;
  final o = h.last & 0xF;
  return ((h[o] & 0x7F) << 24) | (h[o + 1] << 16) | (h[o + 2] << 8) | h[o + 3];
}

int _pow10(int n) {
  var r = 1;
  while (n-- > 0) {
    r *= 10;
  }
  return r;
}

const _steamAlphabet = '23456789BCDFGHJKMNPQRTVWXY';

/// Sinh mã của [account] tại thời điểm [now]. Với HOTP, mã phụ thuộc bộ đếm chứ không phụ thuộc giờ.
String generateCode(Account account, DateTime now) {
  final seconds = now.millisecondsSinceEpoch ~/ 1000;
  switch (account.type) {
    case OtpType.hotp:
      return hotp(account.secret, account.counter,
          digits: account.digits, algorithm: account.algorithm);
    case OtpType.totp:
      return hotp(account.secret, seconds ~/ account.period,
          digits: account.digits, algorithm: account.algorithm);
    case OtpType.steam:
      var v = _truncate(account.secret, seconds ~/ account.period, OtpAlgorithm.sha1);
      final out = StringBuffer();
      for (var i = 0; i < 5; i++) {
        out.write(_steamAlphabet[v % _steamAlphabet.length]);
        v ~/= _steamAlphabet.length;
      }
      return out.toString();
    case OtpType.motp:
      final text = '${seconds ~/ 10}${hexEncode(account.secret)}${account.pin}';
      return c.md5.convert(utf8.encode(text)).toString().substring(0, 6);
    case OtpType.yandex:
      return _yandex(account.secret, account.pin, seconds ~/ account.period);
  }
}

/// Yandex Key: khoá trộn với PIN, ra 8 chữ cái.
String _yandex(Uint8List secret, String pin, int counter) {
  // 16 byte đầu là khoá, phần sau chỉ để kiểm tra gõ nhầm.
  final seed = secret.length > 16 ? secret.sublist(0, 16) : secret;
  var key = c.sha256.convert([...utf8.encode(pin), ...seed]).bytes;
  if (key.first == 0) key = key.sublist(1);
  final h = c.Hmac(c.sha256, key).convert(Uint8List(8)..buffer.asByteData().setUint64(0, counter)).bytes;
  final o = h.last & 0xF;
  // BigInt để chạy đúng cả khi biên dịch sang JavaScript.
  var v = BigInt.from(h[o] & 0x7F);
  for (var i = 1; i < 8; i++) {
    v = (v << 8) | BigInt.from(h[o + i]);
  }
  final base = BigInt.from(26), out = List.filled(8, 0);
  for (var i = 7; i >= 0; i--) {
    out[i] = 97 + (v % base).toInt();
    v ~/= base;
  }
  return String.fromCharCodes(out);
}

/// Thời gian còn lại của mã hiện tại.
Duration remaining(Account account, DateTime now) {
  final p = account.period * 1000;
  return Duration(milliseconds: p - now.millisecondsSinceEpoch % p);
}
