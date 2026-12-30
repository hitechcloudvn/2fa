import 'dart:convert';
import 'dart:typed_data';

import '../account.dart';
import '../base32.dart';
import '../messages.dart';
import '../otp.dart';
import 'importer.dart';
import 'sqlite_reader.dart';

bool looksLikeSqlite(Uint8List b) =>
    b.length >= 100 && latin1.decode(b.sublist(0, 15)) == 'SQLite format 3';

/// Cơ sở dữ liệu lấy trực tiếp từ máy Android đã root hoặc từ bản sao lưu:
/// Microsoft Authenticator (`PhoneFactor`) và Google Authenticator (`databases`).
ImportResult importSqlite(Uint8List bytes) {
  final db = SqliteReader(bytes);
  final rows = db.table('accounts');
  if (rows == null) throw FormatException(tr('Cơ sở dữ liệu không có bảng tài khoản', 'The database has no accounts table'));
  if (rows.isEmpty) {
    throw FormatException(
        tr('Bảng tài khoản trống. Nếu cạnh tệp này có tệp "-wal", hãy mở và lưu lại bằng SQLite trước khi nhập', 'The accounts table is empty. If there is a "-wal" file next to it, open and save it with SQLite before importing'));
  }
  final c = ImportCollector();
  if (rows.first.containsKey('oath_secret_key')) {
    for (final r in rows) {
      final type = r['account_type'];
      final key = '${r['oath_secret_key'] ?? ''}'.trim();
      final label = '${r['name'] ?? ''}';
      if (key.isEmpty && '${r['encrypted_oath_secret_key'] ?? ''}'.isNotEmpty) {
        c.errors.add(tr('$label: khoá đã bị Microsoft Authenticator mã hoá, hãy thiết lập lại ở trang của dịch vụ',
            '$label: the key is encrypted by Microsoft Authenticator, set it up again on the service\'s site'));
        continue;
      }
      if (key.isEmpty) {
        c.errors.add(tr('$label: tài khoản chỉ dùng phê duyệt đẩy, không có mã để chuyển', '$label: push approval only, there is no code to transfer'));
        continue;
      }
      c.add(
          label,
          () => Account(
                issuer: label,
                name: '${r['username'] ?? ''}',
                // Tài khoản Microsoft (loại 1) lưu khoá dạng Base64 và dùng mã 8 số.
                secret: type == 1 ? base64.decode(key) : base32Decode(key),
                digits: type == 1 ? 8 : 6,
              ));
    }
    return c.finish('Microsoft Authenticator');
  }
  if (rows.first.containsKey('secret')) {
    for (final r in rows) {
      var name = '${r['email'] ?? r['original_name'] ?? ''}';
      var issuer = '${r['issuer'] ?? ''}';
      if (issuer.isEmpty && name.contains(':')) issuer = name.split(':').first;
      if (issuer.isNotEmpty && name.startsWith('$issuer:')) name = name.substring(issuer.length + 1);
      c.add(
          name,
          () => Account(
                issuer: issuer.trim(),
                name: name.trim(),
                secret: base32Decode('${r['secret']}'),
                type: r['type'] == 1 ? OtpType.hotp : OtpType.totp,
                counter: r['counter'] as int? ?? 0,
              ));
    }
    return c.finish('Google Authenticator');
  }
  throw FormatException(tr('Không nhận ra cơ sở dữ liệu này', 'This database is not recognised'));
}
