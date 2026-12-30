import 'dart:convert';
import 'dart:typed_data';

import '../account.dart';
import '../envelope.dart';
import '../google_migration.dart';
import '../messages.dart';
import '../otpauth_uri.dart';
import 'csv.dart';
import 'encrypted.dart';
import 'json_formats.dart';
import 'keepass.dart';
import 'managers.dart';
import 'sqlite_formats.dart';
import 'zip.dart';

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
      if (a.secret.isEmpty) throw FormatException(tr('Thiếu khoá bí mật', 'The secret key is missing'));
      accounts.add(a);
    } on FormatException catch (e) {
      errors.add('${label.isEmpty ? tr('(không tên)', '(no name)') : label}: ${e.message}');
    } on TypeError {
      errors.add('${label.isEmpty ? tr('(không tên)', '(no name)') : label}${tr(': thiếu thông tin', ': missing information')}');
    }
  }

  /// Các mục đúng kiểu trong [items]. Mục lạ được ghi lại rồi bỏ qua, nhưng toàn mục lạ thì là nhận nhầm định dạng.
  Iterable<Map> maps(Object? items) sync* {
    if ((items as List).isNotEmpty && !items.any((e) => e is Map)) throw TypeError();
    for (final e in items) {
      if (e is Map) {
        yield e;
      } else {
        add('', () => throw TypeError());
      }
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
  if (looksLikeStratumEncrypted(bytes)) {
    return importStratum(jsonDecode(await openStratum(bytes, _need(password, 'Stratum'))) as Map);
  }
  if (looksLikeKdbx(bytes)) return openKdbx(bytes, _need(password, 'KeePass'));
  if (looksLikeZip(bytes)) return _importZip(bytes, password);
  final String text;
  try {
    text = (_utf16(bytes) ?? utf8.decode(bytes)).replaceFirst('\uFEFF', '').trim();
  } on FormatException {
    throw FormatException(tr('Không nhận ra định dạng tệp này', 'This file format is not recognised'));
  }
  return importText(text, password: password);
}

/// "Unicode Text" của Excel và Notepad. Null nếu không mang dấu UTF-16.
String? _utf16(Uint8List b) {
  if (b.length < 2 || b.length.isOdd) return null;
  final little = b[0] == 0xFF && b[1] == 0xFE;
  if (!little && !(b[0] == 0xFE && b[1] == 0xFF)) return null;
  final d = ByteData.sublistView(b), order = little ? Endian.little : Endian.big;
  return String.fromCharCodes([for (var i = 0; i < b.length; i += 2) d.getUint16(i, order)]);
}

/// Tệp ZIP của trình quản lý mật khẩu: đọc các tệp dữ liệu bên trong, bỏ qua ảnh và tệp đính kèm.
Future<ImportResult> _importZip(Uint8List bytes, String? password) async {
  final files = readZip(bytes, want: (n) => RegExp(r'\.(json|data|csv|txt|xml|2fas)$', caseSensitive: false).hasMatch(n));
  final accounts = <Account>[], errors = <String>[], sources = <String>{};
  FormatException? bad;
  for (final MapEntry(key: name, value: data) in files.entries) {
    try {
      if (looksLikeZip(data)) continue;
      final r = await importBytes(data, password: password);
      accounts.addAll(r.accounts);
      errors.addAll(r.errors);
      sources.add(r.source);
    } on FormatException catch (e) {
      // Trong tệp của Dashlane có cả danh sách thẻ, ghi chú: không có mã 2FA thì thôi. Chỉ báo khi không đọc được tệp nào.
      bad ??= FormatException('$name: ${e.message}');
    }
  }
  if (sources.isEmpty) throw bad ?? FormatException(tr('Không nhận ra định dạng tệp này', 'This file format is not recognised'));
  return ImportResult(sources.join(', '), accounts, errors);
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
      throw FormatException(tr('Tệp JSON bị hỏng hoặc chưa tải xong', 'The JSON file is corrupted or incomplete'));
    }
    try {
      return await _importJson(json, password);
    } on TypeError {
      throw FormatException(tr('Tệp thiếu dữ liệu hoặc sai cấu trúc', 'The file has missing data or a wrong structure'));
    }
  }
  // Dòng đầu là tên cột thì là CSV, dù các ô bên dưới chứa địa chỉ.
  final uri = RegExp(r'^\s*(otpauth|otpauth-migration|steam|motp)://', multiLine: true, caseSensitive: false).firstMatch(text);
  if (uri != null && (uri.start == 0 || !text.split('\n').first.contains(','))) {
    return importUriList(text);
  }
  if (looksLikeKeePassXml(text)) return importKeePassXml(text);
  final csv = importCsv(text);
  if (csv != null) return csv;
  throw FormatException(tr('Không nhận ra định dạng tệp này', 'This file format is not recognised'));
}

/// Danh sách `otpauth://` mỗi dòng một mục (Ente, WinAuth, FreeOTP+, 2FAuth...).
ImportResult importUriList(String text, {String source = 'otpauth'}) {
  final c = ImportCollector();
  var n = 0;
  for (final line in const LineSplitter().convert(text)) {
    n++;
    if (line.trim().isEmpty) continue;
    if (isMigrationUri(line)) {
      final MigrationBatch b;
      try {
        b = parseMigration(line);
      } on FormatException catch (e) {
        c.errors.add('${tr('Dòng {0}', 'Line {0}', [n])}: ${e.message}');
        continue;
      }
      c.accounts.addAll(b.accounts);
      if (b.skipped > 0) c.errors.add(tr('Dòng {0}: {1} tài khoản dùng thuật toán không hỗ trợ', 'Line {0}: {1} accounts use an unsupported algorithm', [n, b.skipped]));
      source = 'Google Authenticator';
      continue;
    }
    c.add(tr('Dòng {0}', 'Line {0}', [n]), () => _withEnteDisplay(line));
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
    if (j.isEmpty) throw FormatException(tr('Tệp không có tài khoản nào', 'The file has no accounts'));
    final first = j.first;
    if (first is Map && first.containsKey('kind') && first.containsKey('timer')) return importRaivo(j);
    if (first is Map && first.containsKey('secret')) return importAndOtp(j);
    throw FormatException(tr('Không nhận ra định dạng tệp này', 'This file format is not recognised'));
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
        throw FormatException(
            tr('Tệp Bitwarden này khoá theo tài khoản. Hãy xuất lại và chọn "Password protected" hoặc JSON thường', 'This Bitwarden file is locked to an account. Export again as "Password protected" or plain JSON'));
      }
      return importBitwarden(jsonDecode(await openBitwarden(j, _need(password, 'Bitwarden'))) as Map);
    }
    return importBitwarden(j);
  }
  if ('${j['app']}'.startsWith('2fauth') && j['data'] is List) return import2FAuth(j);
  if (j['accounts'] case final List a when a.any((x) => x is Map && x['vaults'] is List)) return import1Password(j);
  if (j['vaults'] is Map) return importProtonPass(j);
  if (j['records'] is List) return importKeeper(j);
  if (j['items'] is List) return importEnpass(j);
  if (j.containsKey('Authenticators')) return importStratum(j);
  if (j.containsKey('tokens') && j.containsKey('tokenOrder')) return importFreeOtp(j);
  if (j['accounts'] is List) return importLastPass(j);
  if (j['entries'] is List) return importProton(j);
  if (j.containsKey('salt') && j.containsKey('content')) {
    throw FormatException(tr('Hãy xuất lại từ Proton Authenticator và không đặt mật khẩu', 'Export again from Proton Authenticator without a password'));
  }
  throw FormatException(tr('Không nhận ra định dạng tệp này', 'This file format is not recognised'));
}
