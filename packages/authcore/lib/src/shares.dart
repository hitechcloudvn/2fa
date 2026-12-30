import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'account.dart';
import 'base32.dart';
import 'messages.dart';

/// Chia mật khẩu thành nhiều mảnh theo cách của Shamir: đủ [need] mảnh bất kỳ thì ghép lại được, thiếu
/// một mảnh thì không biết thêm gì, kể cả độ dài. Mỗi mảnh cất một nơi hoặc giao một người.
class RecoveryShare {
  RecoveryShare._(this.setId, this.need, this.index, this._data);

  /// Phân biệt các lần chia khác nhau.
  final int setId;
  final int need, index;
  final Uint8List _data;

  static const _prefix = 'htc2fa://share?d=';
  static bool looksLike(String text) => text.trim().toLowerCase().startsWith(_prefix) || RegExp(r'^\s*HTCS', caseSensitive: false).hasMatch(text);

  Uint8List get _bytes {
    final body = [setId >> 8, setId & 255, need, index, ..._data];
    return Uint8List.fromList([...body, ...sha256.convert(body).bytes.take(3)]);
  }

  /// Dạng để chép tay, chia nhóm bốn ký tự.
  String get text => 'HTCS-${base32Encode(_bytes).replaceAllMapped(RegExp('.{4}(?=.)'), (m) => '${m[0]}-')}';

  /// Dạng để đưa vào mã QR.
  String get uri => '$_prefix${base32Encode(_bytes)}';

  factory RecoveryShare.parse(String input) {
    final bad = FormatException(tr('Mảnh khôi phục không đúng, hãy kiểm tra lại từng ký tự', 'The recovery piece is not valid, please check every character'));
    var s = input.trim();
    s = s.toLowerCase().startsWith(_prefix) ? s.substring(_prefix.length) : s.replaceFirst(RegExp(r'^HTCS[\s-]*', caseSensitive: false), '');
    final Uint8List b;
    try {
      b = base32Decode(s);
    } on FormatException {
      throw bad;
    }
    if (b.length < 4 + _block + 3 || (b.length - 7) % _block != 0) throw bad;
    final body = b.sublist(0, b.length - 3), sum = sha256.convert(body).bytes;
    if ([0, 1, 2].any((i) => b[body.length + i] != sum[i]) || body[2] < 2 || body[3] == 0) throw bad;
    return RecoveryShare._(body[0] << 8 | body[1], body[2], body[3], body.sublist(4));
  }
}

const _block = 32;

List<RecoveryShare> splitPassword(String password, {required int total, required int need}) {
  if (need < 2 || need > total || total > 10) throw ArgumentError('need $need, total $total');
  final text = utf8.encode(password);
  // Bốn byte kiểm tra, hai byte độ dài, rồi độn cho tròn khối để mảnh không lộ độ dài mật khẩu.
  final plain = [...sha256.convert(text).bytes.take(4), text.length >> 8, text.length & 255, ...text];
  final secret = Uint8List((plain.length + _block - 1) ~/ _block * _block)..setAll(0, plain);
  final id = randomBytes(2), shares = [for (var i = 0; i < total; i++) Uint8List(secret.length)];
  for (var pos = 0; pos < secret.length; pos++) {
    final poly = [secret[pos], ...randomBytes(need - 1)];
    for (var i = 0; i < total; i++) {
      var y = 0;
      for (final c in poly.reversed) {
        y = _mul(y, i + 1) ^ c;
      }
      shares[i][pos] = y;
    }
  }
  return [for (var i = 0; i < total; i++) RecoveryShare._(id[0] << 8 | id[1], need, i + 1, shares[i])];
}

/// Ghép lại mật khẩu. Ném [FormatException] nếu thiếu mảnh hoặc các mảnh không cùng một lần chia.
String joinShares(Iterable<RecoveryShare> shares) {
  final byIndex = {for (final s in shares) s.index: s}, first = byIndex.values.firstOrNull;
  if (first == null || byIndex.values.any((s) => s.setId != first.setId || s.need != first.need || s._data.length != first._data.length)) {
    throw FormatException(tr('Các mảnh không cùng một bộ', 'The pieces do not belong to the same set'));
  }
  if (byIndex.length < first.need) {
    throw FormatException(tr('Cần thêm {0} mảnh nữa', '{0} more pieces are needed', [first.need - byIndex.length]));
  }
  final used = byIndex.values.take(first.need).toList(), secret = Uint8List(first._data.length);
  for (final a in used) {
    // Hệ số Lagrange tại 0. Trong GF(256), trừ cũng là XOR.
    var k = 1;
    for (final b in used) {
      if (b != a) k = _mul(k, _mul(b.index, _inverse(a.index ^ b.index)));
    }
    for (var i = 0; i < secret.length; i++) {
      secret[i] ^= _mul(a._data[i], k);
    }
  }
  final length = secret[4] << 8 | secret[5];
  if (length <= secret.length - 6) {
    final text = secret.sublist(6, 6 + length), sum = sha256.convert(text).bytes;
    if ([0, 1, 2, 3].every((i) => sum[i] == secret[i])) return utf8.decode(text);
  }
  throw FormatException(tr('Các mảnh không cùng một bộ', 'The pieces do not belong to the same set'));
}

/// Nhân trong GF(256) với đa thức của AES. Không tra bảng, không rẽ nhánh theo dữ liệu.
int _mul(int a, int b) {
  var r = 0;
  for (var i = 0; i < 8; i++) {
    r ^= -(b & 1) & a;
    a = (a << 1) ^ (-(a >> 7) & 0x11b);
    b >>= 1;
  }
  return r;
}

int _inverse(int a) {
  var r = 1;
  for (var i = 0; i < 254; i++) {
    r = _mul(r, a);
  }
  return r;
}
