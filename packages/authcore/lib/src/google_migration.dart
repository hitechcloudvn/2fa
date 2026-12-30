import 'dart:convert';
import 'dart:typed_data';

import 'account.dart';
import 'messages.dart';
import 'otp.dart';

/// Một mã QR trong loạt mã "Chuyển tài khoản" của Google Authenticator.
class MigrationBatch {
  MigrationBatch(this.accounts, this.size, this.index, this.batchId, this.skipped);
  final List<Account> accounts;
  final int size, index, batchId;

  /// Số tài khoản không đọc được (thuật toán MD5 hoặc loại lạ).
  final int skipped;
}

bool isMigrationUri(String text) => text.trim().toLowerCase().startsWith('otpauth-migration://');

/// Đọc `otpauth-migration://offline?data=...`. Mã hỏng kiểu gì cũng ném [FormatException].
MigrationBatch parseMigration(String text) {
  try {
    return _parseMigration(text);
  } on Error {
    // Trường sai kiểu hoặc phần trăm sai chuẩn.
    throw FormatException(tr('Dữ liệu bị hỏng', 'The data is corrupted'));
  }
}

MigrationBatch _parseMigration(String text) {
  final raw = Uri.parse(text.trim()).query.split('&').firstWhere(
      (p) => p.startsWith('data='),
      orElse: () => throw FormatException(tr('Mã chuyển tài khoản thiếu dữ liệu', 'The transfer code has no data')));
  var data = Uri.decodeComponent(raw.substring(5)).replaceAll(' ', '+');
  data = data.padRight((data.length + 3) ~/ 4 * 4, '=');
  final accounts = <Account>[];
  var size = 1, index = 0, id = 0, skipped = 0;
  _Reader(base64.decode(data)).fields((field, value) {
    switch (field) {
      case 1:
        final a = _parseParameters(value as Uint8List);
        a == null ? skipped++ : accounts.add(a);
      case 3:
        size = value as int;
      case 4:
        index = value as int;
      case 5:
        id = value as int;
    }
  });
  return MigrationBatch(accounts, size < 1 ? 1 : size, index, id, skipped);
}

Account? _parseParameters(Uint8List bytes) {
  var secret = Uint8List(0);
  var name = '', issuer = '';
  var algorithm = 1, digits = 1, type = 2, counter = 0;
  _Reader(bytes).fields((field, value) {
    switch (field) {
      case 1:
        secret = value as Uint8List;
      case 2:
        name = utf8.decode(value as Uint8List, allowMalformed: true);
      case 3:
        issuer = utf8.decode(value as Uint8List, allowMalformed: true);
      case 4:
        algorithm = value as int;
      case 5:
        digits = value as int;
      case 6:
        type = value as int;
      case 7:
        counter = value as int;
    }
  });
  final alg = switch (algorithm) {
    0 || 1 => OtpAlgorithm.sha1,
    2 => OtpAlgorithm.sha256,
    3 => OtpAlgorithm.sha512,
    _ => null,
  };
  final otp = switch (type) { 1 => OtpType.hotp, 0 || 2 => OtpType.totp, _ => null };
  if (alg == null || otp == null || secret.isEmpty) return null;
  // Google thường ghép "Nhà cung cấp:tài khoản" vào tên.
  if (issuer.isEmpty && name.contains(':')) {
    issuer = name.substring(0, name.indexOf(':')).trim();
  }
  if (issuer.isNotEmpty && name.startsWith('$issuer:')) {
    name = name.substring(issuer.length + 1).trim();
  }
  return Account(
      issuer: issuer,
      name: name,
      secret: secret,
      type: otp,
      algorithm: alg,
      digits: digits == 2 ? 8 : 6,
      counter: counter);
}

/// Google Authenticator chỉ nhận TOTP chu kỳ 30 giây và HOTP, 6 hoặc 8 chữ số.
bool canMigrateToGoogle(Account a) =>
    (a.type == OtpType.hotp || (a.type == OtpType.totp && a.period == 30)) &&
    (a.digits == 6 || a.digits == 8);

/// Tạo loạt mã QR để Google Authenticator (và ứng dụng tương thích) quét. Tài khoản không
/// biểu diễn được bị bỏ qua, xem [canMigrateToGoogle]. Mỗi mã nhiều nhất [perCode] tài khoản và [_maxCode] byte:
/// tên dài mà dồn đủ mười thì quá sức chứa của mã QR.
List<String> buildMigration(List<Account> accounts, {int perCode = 10}) {
  final groups = <List<Uint8List>>[];
  var used = 0;
  for (final a in accounts.where(canMigrateToGoogle)) {
    final p = _Writer()
      ..bytes(1, a.secret)
      ..bytes(2, utf8.encode(a.name))
      ..bytes(3, utf8.encode(a.issuer))
      ..varint(4, a.algorithm.index + 1)
      ..varint(5, a.digits == 8 ? 2 : 1)
      ..varint(6, a.type == OtpType.hotp ? 1 : 2);
    if (a.type == OtpType.hotp) p.varint(7, a.counter);
    final one = p.out.toBytes();
    if (groups.isEmpty || groups.last.length >= perCode || used + one.length > _maxCode) {
      groups.add([]);
      used = 0;
    }
    groups.last.add(one);
    used += one.length;
  }
  final r = randomBytes(4);
  final batchId = ((r[0] & 0x7F) << 24) | (r[1] << 16) | (r[2] << 8) | r[3];
  return [
    for (final (i, group) in groups.indexed)
      () {
        final w = _Writer();
        for (final one in group) {
          w.bytes(1, one);
        }
        w
          ..varint(2, 1)
          ..varint(3, groups.length)
          ..varint(4, i)
          ..varint(5, batchId);
        return 'otpauth-migration://offline?data=${Uri.encodeComponent(base64.encode(w.out.toBytes()))}';
      }()
  ];
}

const _maxCode = 1200;

class _Reader {
  _Reader(this.data);
  final Uint8List data;
  int _pos = 0;

  int _varint() {
    var result = 0, shift = 0;
    while (true) {
      if (_pos >= data.length || shift > 63) throw FormatException(tr('Dữ liệu bị hỏng', 'The data is corrupted'));
      final b = data[_pos++];
      result |= (b & 0x7F) << shift;
      if (b < 0x80) return result;
      shift += 7;
    }
  }

  void fields(void Function(int field, Object value) visit) {
    while (_pos < data.length) {
      final tag = _varint();
      switch (tag & 7) {
        case 0:
          visit(tag >> 3, _varint());
        case 2:
          final n = _varint();
          if (n < 0 || _pos + n > data.length) throw FormatException(tr('Dữ liệu bị hỏng', 'The data is corrupted'));
          visit(tag >> 3, Uint8List.sublistView(data, _pos, _pos + n));
          _pos += n;
        case 1:
          _pos += 8;
        case 5:
          _pos += 4;
        default:
          throw FormatException(tr('Dữ liệu bị hỏng', 'The data is corrupted'));
      }
    }
  }
}

class _Writer {
  final out = BytesBuilder();
  void _raw(int v) {
    while (v > 0x7F) {
      out.addByte((v & 0x7F) | 0x80);
      v >>= 7;
    }
    out.addByte(v);
  }

  void varint(int field, int v) {
    _raw(field << 3);
    _raw(v);
  }

  void bytes(int field, List<int> v) {
    _raw(field << 3 | 2);
    _raw(v.length);
    out.add(v);
  }
}
