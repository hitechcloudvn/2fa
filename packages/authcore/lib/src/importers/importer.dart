import 'dart:convert';
import 'dart:typed_data';

import '../account.dart';
import '../envelope.dart';
import '../google_migration.dart';
import '../otpauth_uri.dart';
import 'csv.dart';
import 'encrypted.dart';
import 'json_formats.dart';
import 'sqlite_formats.dart';

/// Tệp được khoá bằng mật khẩu và người gọi chưa truyền mật khẩu.
class PasswordRequired implements Exception {
  PasswordRequired(this.source);
  final String source;
}

class ImportResult {
  ImportResult(this.source, this.accounts, this.errors);

  /// Tên ứng dụng gốc, để hiện cho người dùng xác nhận.
  final String source;
  final List<Account> accounts;

  /// Các mục không đọc được, kèm lý do.
  final List<String> errors;
}

/// Đọc từng mục, gom lỗi lại thay vì bỏ cả tệp vì một mục hỏng.
class ImportCollector {
  final accounts = <Account>[];
  final errors = <String>[];

  void add(String label, Account? Function() read) {
    try {
      final a = read();
      if (a == null) return;
      if (a.secret.isEmpty) throw const FormatException('Thiếu khoá bí mật');
      accounts.add(a);
    } on FormatException catch (e) {
      errors.add('${label.isEmpty ? '(không tên)' : label}: ${e.message}');
    } on TypeError {
      errors.add('${label.isEmpty ? '(không tên)' : label}: thiếu thông tin');
    }
  }

  ImportResult finish(String source) => ImportResult(source, accounts, errors);
}

/// Tự nhận dạng định dạng và đọc. Ném [PasswordRequired] nếu cần mật khẩu,
/// [WrongPasswordException] nếu sai, [FormatException] nếu không nhận ra tệp.
Future<ImportResult> importBytes(Uint8List bytes, {String? password}) async {
  if (looksLikeSqlite(bytes)) return importSqlite(bytes);
  if (looksLikeAndOtpEncrypted(bytes)) {
    return importAndOtp(jsonDecode(await openAndOtp(bytes, _need(password, 'andOTP'))) as List);
  }
  final String text;
  try {
    text = utf8.decode(bytes).replaceFirst('\uFEFF', '').trim();
  } on FormatException {
    throw const FormatException('Không nhận ra định dạng tệp này');
  }
  return importText(text, password: password);
}

String _need(String? password, String source) =>
    password ?? (throw PasswordRequired(source));

Future<ImportResult> importText(String text, {String? password}) async {
  text = text.trim();
  if (text.startsWith('{') || text.startsWith('[')) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const FormatException('Tệp JSON bị hỏng hoặc chưa tải xong');
    }
    try {
      return await _importJson(json, password);
    } on TypeError {
      throw const FormatException('Tệp thiếu dữ liệu hoặc sai cấu trúc');
    }
  }
  if (RegExp(r'^\s*(otpauth|otpauth-migration|steam|motp)://', multiLine: true, caseSensitive: false)
          .hasMatch(text) &&
      !text.split('\n').first.contains(',')) {
    return importUriList(text);
  }
  final csv = importCsv(text);
  if (csv != null) return csv;
  throw const FormatException('Không nhận ra định dạng tệp này');
}

/// Danh sách `otpauth://` mỗi dòng một mục (Ente, WinAuth, FreeOTP+, 2FAuth...).
ImportResult importUriList(String text, {String source = 'otpauth'}) {
  final c = ImportCollector();
  var n = 0;
  for (final line in const LineSplitter().convert(text)) {
    n++;
    if (line.trim().isEmpty) continue;
    if (isMigrationUri(line)) {
      final b = parseMigration(line);
      c.accounts.addAll(b.accounts);
      if (b.skipped > 0) c.errors.add('Dòng $n: ${b.skipped} tài khoản dùng thuật toán không hỗ trợ');
      source = 'Google Authenticator';
      continue;
    }
    c.add('Dòng $n', () => _withEnteDisplay(line));
  }
  return c.finish(source);
}

/// Ente gắn thêm thẻ, ghi chú, trạng thái ghim vào tham số `codeDisplay`.
Account? _withEnteDisplay(String line) {
  final a = parseOtpAuth(line);
  final raw = RegExp(r'[?&]codeDisplay=([^&]*)').firstMatch(line)?[1];
  if (raw == null) return a;
  try {
    final j = jsonDecode(Uri.decodeComponent(raw)) as Map;
    if (j['trashed'] == true) return null;
    return a.copyWith(
      pinned: j['pinned'] == true,
      note: j['note'] as String? ?? '',
      tags: (j['tags'] as List? ?? const []).cast<String>(),
    );
  } on Object {
    return a; // Phần trang trí hỏng thì vẫn giữ mã.
  }
}

Future<ImportResult> _importJson(Object? j, String? password) async {
  if (j is List) {
    if (j.isEmpty) throw const FormatException('Tệp không có tài khoản nào');
    final first = j.first;
    if (first is Map && first.containsKey('kind') && first.containsKey('timer')) return importRaivo(j);
    if (first is Map && first.containsKey('secret')) return importAndOtp(j);
    throw const FormatException('Không nhận ra định dạng tệp này');
  }
  j as Map;
  if (BackupEnvelope.looksLike(j)) {
    final (accounts, _) = await BackupEnvelope.decrypt(
        utf8.encode(jsonEncode(j)), _need(password, 'HiTechCloud 2FA'));
    return ImportResult('HiTechCloud 2FA', accounts, const []);
  }
  if (j.containsKey('header') && j.containsKey('db')) {
    return importAegis(j['db'] is String ? await openAegis(j, _need(password, 'Aegis')) : j['db'] as Map);
  }
  if (j.containsKey('services') || j.containsKey('servicesEncrypted')) {
    final enc = j['servicesEncrypted'] as String?;
    final services = enc != null && enc.isNotEmpty
        ? jsonDecode(await open2fas(enc, _need(password, '2FAS'))) as List
        : j['services'] as List;
    return import2fas(services, j['groups'] as List? ?? const []);
  }
  if (j.containsKey('encryptedData') && j.containsKey('kdfParams')) {
    return importUriList(await openEnte(j, _need(password, 'Ente Auth')), source: 'Ente Auth');
  }
  if (j.containsKey('encrypted') && (j.containsKey('items') || j.containsKey('data'))) {
    if (j['encrypted'] == true) {
      if (j['passwordProtected'] != true) {
        throw const FormatException(
            'Tệp Bitwarden này khoá theo tài khoản. Hãy xuất lại và chọn "Password protected" hoặc JSON thường');
      }
      return importBitwarden(jsonDecode(await openBitwarden(j, _need(password, 'Bitwarden'))) as Map);
    }
    return importBitwarden(j);
  }
  if (j.containsKey('Authenticators')) return importStratum(j);
  if (j.containsKey('tokens') && j.containsKey('tokenOrder')) return importFreeOtp(j);
  if (j['accounts'] is List) return importLastPass(j);
  if (j['entries'] is List) return importProton(j);
  if (j.containsKey('salt') && j.containsKey('content')) {
    throw const FormatException('Hãy xuất lại từ Proton Authenticator và không đặt mật khẩu');
  }
  throw const FormatException('Không nhận ra định dạng tệp này');
}
