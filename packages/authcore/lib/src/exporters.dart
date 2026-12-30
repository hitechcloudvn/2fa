import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:cryptography/cryptography.dart' show AesCbc, MacAlgorithm, SecretKey;
import 'package:pointycastle/export.dart' show Scrypt, ScryptParameters;

import 'account.dart';
import 'base32.dart';
import 'envelope.dart';
import 'importers/encrypted.dart';
import 'otp.dart';
import 'otpauth_uri.dart';

/// Ứng dụng hoặc định dạng nhận tệp xuất ra.
enum ExportTarget {
  aegis('Aegis', 'aegis', 'json', locks: true),
  twofas('2FAS', '2fas', '2fas', locks: true),
  bitwarden('Bitwarden', 'bitwarden', 'json', locks: true),
  stratum('Stratum', 'stratum', 'stratum', locks: true),
  andotp('andOTP', 'andotp', 'json', locks: true),
  csv('CSV', 'otpauth', 'csv'),
  uris('otpauth', 'otpauth', 'txt');

  const ExportTarget(this.label, this._file, this._extension, {this.locks = false});
  final String label, _file, _extension;

  /// Ứng dụng đó mở được tệp có mật khẩu.
  final bool locks;

  String fileName({bool locked = false}) => '$_file-export.$_extension${locked && this == andotp ? '.aes' : ''}';

  /// Ứng dụng kia có sinh đúng mã cho [a] không. Đưa sang mà ra mã sai còn tệ hơn là báo trước.
  bool supports(Account a) => switch (this) {
        aegis || uris || csv => true,
        twofas => switch (a.type) {
            OtpType.totp => a.digits >= 5 && a.digits <= 8 && const {10, 30, 60, 90}.contains(a.period),
            OtpType.hotp => a.digits >= 5 && a.digits <= 8,
            OtpType.steam => true,
            _ => false,
          },
        bitwarden => a.type == OtpType.steam || (a.type == OtpType.totp && a.digits <= 10),
        stratum => a.type == OtpType.totp || a.type == OtpType.hotp ? a.digits >= 6 && a.digits <= (a.type == OtpType.hotp ? 8 : 10) : true,
        andotp => a.type == OtpType.totp || a.type == OtpType.hotp || a.type == OtpType.steam,
      };

  /// Chia thành phần xuất được và phần phải bỏ lại. Stratum lấy khoá bí mật làm khoá chính nên chỉ giữ được một trong các
  /// mục cùng khoá.
  (List<Account> fit, List<Account> left) split(List<Account> accounts) {
    final fit = <Account>[], left = <Account>[], seen = <String>{};
    for (final a in accounts) {
      (supports(a) && (this != stratum || seen.add(_b32(a))) ? fit : left).add(a);
    }
    return (fit, left);
  }
}

/// Dựng tệp cho [target]. Có [password] thì mã hoá theo đúng cách ứng dụng đó dùng, để nó tự hỏi mật khẩu rồi mở được.
/// Chỉ gồm những mục [ExportTarget.split] cho là xuất được.
Future<Uint8List> buildExport(ExportTarget target, List<Account> all, {String? password}) async {
  final (accounts, _) = target.split(all);
  if (password != null) {
    if (!target.locks) throw ArgumentError.value(target, 'target');
    return switch (target) {
      ExportTarget.aegis => _lockAegis(accounts, password),
      ExportTarget.twofas => _lock2fas(accounts, password),
      ExportTarget.bitwarden => _lockBitwarden(accounts, password),
      ExportTarget.stratum => _lockStratum(accounts, password),
      _ => _lockAndOtp(accounts, password),
    };
  }
  return buildPlainExport(target, accounts);
}

/// Tệp không mã hoá. [accounts] đã qua [ExportTarget.split].
Uint8List buildPlainExport(ExportTarget target, List<Account> accounts) {
  return utf8.encode(switch (target) {
    ExportTarget.aegis => exportAegis(accounts),
    ExportTarget.twofas => _pretty(_twofas(accounts)),
    ExportTarget.bitwarden => _pretty(_bitwarden(accounts)),
    ExportTarget.stratum => _pretty(_stratum(accounts)),
    ExportTarget.andotp => _pretty(_andOtp(accounts)),
    ExportTarget.csv => exportCsv(accounts),
    ExportTarget.uris => exportUriList(accounts),
  });
}

String _pretty(Object json) => const JsonEncoder.withIndent('  ').convert(json);

/// Mã định danh dạng UUID bản 4, vì các ứng dụng kia từ chối dạng khác.
String _uuid([String? id]) {
  final h = (id ?? newId()).split('');
  h[12] = '4';
  h[16] = '89ab'[int.parse(h[16], radix: 16) & 3];
  final s = h.join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
}

/// Mỗi nhãn một mã, dùng cho nhóm và thư mục ở ứng dụng kia.
Map<String, String> _groups(List<Account> accounts) => {for (final t in {for (final a in accounts) ...a.tags}) t: _uuid()};

String _b32(Account a) => a.type == OtpType.motp ? hexEncode(a.secret) : base32Encode(a.secret);

/// Mỗi dòng một địa chỉ `otpauth://`. Hầu hết ứng dụng 2FA nhập được, nhưng KHÔNG mã hoá.
String exportUriList(List<Account> accounts) => '${accounts.map(toOtpAuth).join('\n')}\n';

/// Đúng thứ tự cột của 1Password, nhiều trình quản lý mật khẩu khác cũng đọc được.
String exportCsv(List<Account> accounts) => toCsv([
      ['Title', 'Url', 'Username', 'Password', 'OTPAuth', 'Favorite', 'Archived', 'Tags', 'Notes'],
      for (final a in accounts) [a.title, '', a.name, '', toOtpAuth(a), '${a.pinned}', 'false', a.tags.join(';'), a.note],
    ]);

/// CSV theo RFC 4180.
String toCsv(List<List<String>> rows) => rows
    .map((r) => '${r.map((s) => RegExp('[",\r\n]').hasMatch(s) || s != s.trim() ? '"${s.replaceAll('"', '""')}"' : s).join(',')}\r\n')
    .join();

/// Kho Aegis không mã hoá. Bitwarden, Ente, 2FAS và Stratum đều nhập được định dạng này.
String exportAegis(List<Account> accounts) =>
    _pretty({'version': 1, 'header': {'slots': null, 'params': null}, 'db': _aegisDb(accounts)});

Map<String, Object?> _aegisDb(List<Account> accounts) {
  final groups = _groups(accounts);
  return {
    'version': 3,
    'entries': [
      for (final a in accounts)
        {
          'type': a.type.name,
          'uuid': _uuid(a.id),
          'name': a.name,
          'issuer': a.issuer,
          'note': a.note,
          'favorite': a.pinned,
          'icon': null,
          'groups': [for (final t in a.tags) groups[t]],
          'info': {
            // Khác các ứng dụng khác, Aegis ghi Base32 cho cả mOTP.
            'secret': base32Encode(a.secret),
            'algo': switch (a.type) { OtpType.motp => 'MD5', OtpType.yandex => 'SHA256', _ => a.algorithm.label },
            'digits': a.digits,
            if (a.type == OtpType.hotp) 'counter': a.counter else 'period': a.period,
            if (a.type == OtpType.motp || a.type == OtpType.yandex) 'pin': a.pin,
          },
        },
    ],
    'groups': [for (final g in groups.entries) {'uuid': g.value, 'name': g.key}],
    'icons_optimized': true,
  };
}

/// Khoá ngẫu nhiên mã hoá dữ liệu, khoá đó bọc bằng khoá suy từ mật khẩu qua scrypt (32768, 8, 1), như Aegis tự làm:
/// https://github.com/beemdevelopment/Aegis/blob/master/docs/vault.md.
Future<Uint8List> _lockAegis(List<Account> accounts, String password) async {
  const n = 1 << 15, r = 8, p = 1;
  final master = randomBytes(32), salt = randomBytes(32), secret = utf8.encode(password);
  final key = await Isolate.run(() => (Scrypt()..init(ScryptParameters(n, r, p, 32, salt))).process(secret));
  // Aegis tách nonce, bản mã và thẻ xác thực thành ba ô.
  (String, Uint8List, String) split(Uint8List b) => (hexEncode(b.sublist(0, 12)), b.sublist(12, b.length - 16), hexEncode(b.sublist(b.length - 16)));
  final (keyNonce, keyData, keyTag) = split(await seal(key, master));
  final (nonce, db, tag) = split(await seal(master, utf8.encode(jsonEncode(_aegisDb(accounts)))));
  return utf8.encode(_pretty({
    'version': 1,
    'header': {
      'slots': [
        {
          'type': 1,
          'uuid': _uuid(),
          'key': hexEncode(keyData),
          'key_params': {'nonce': keyNonce, 'tag': keyTag},
          'n': n,
          'r': r,
          'p': p,
          'salt': hexEncode(salt),
          'repaired': true,
          'is_backup': false,
        },
      ],
      'params': {'nonce': nonce, 'tag': tag},
    },
    'db': base64.encode(db),
  }));
}

Map<String, Object?> _twofas(List<Account> accounts, [Map<String, String>? groups, String? services, String? reference]) {
  final now = DateTime.now().millisecondsSinceEpoch;
  groups ??= _groups(accounts);
  return {
    'services': services == null ? _twofasServices(accounts, groups) : const <Object>[],
    'groups': [for (final g in groups.entries) {'id': g.value, 'name': g.key, 'isExpanded': true, 'updatedAt': now}],
    'updatedAt': now,
    'schemaVersion': 4,
    'appVersionCode': 5000000,
    'appVersionName': '5.0.0',
    'appOrigin': 'android',
    'servicesEncrypted': ?services,
    'reference': ?reference,
  };
}

List<Object> _twofasServices(List<Account> accounts, Map<String, String> groups) => [
      for (final (i, a) in accounts.indexed)
        {
          'name': a.title,
          'secret': _b32(a),
          'updatedAt': a.updatedAt,
          'serviceTypeID': null,
          'otp': {
            'link': null,
            'label': a.name,
            'account': a.name,
            'issuer': a.issuer,
            'digits': a.digits,
            'period': a.type == OtpType.hotp ? null : a.period,
            'algorithm': a.algorithm.label,
            'counter': a.type == OtpType.hotp ? a.counter : null,
            'tokenType': a.type.name.toUpperCase(),
            'source': 'Manual',
          },
          'order': {'position': i},
          'badge': null,
          'icon': null,
          'groupId': a.tags.isEmpty ? null : groups[a.tags.first],
        },
    ];

/// Câu 2FAS mã hoá kèm để biết mật khẩu nhập vào có đúng không, lấy nguyên từ mã nguồn của họ.
const _twofasReference = 'tRViSsLKzd86Hprh4ceC2OP7xazn4rrt4xhfEUbOjxLX8Rc3mkISXE0lWbmnWfggogbBJhtYgpK6fMl1D6mtsy92R3HkdGfwuXbzLebqVFJsR7IZ2w58'
    't938iymwG4824igYy1wi6n2WDpO1Q1P69zwJGs2F5a1qP4MyIiDSD7NCV2OvidXQCBnDlGfmz0f1BQySRkkt4ryiJeCjD2o4QsveJ9uDBUn8ELyOrESv5R5DMDkD4iAF8TXU7KyoJujd';

Future<Uint8List> _lock2fas(List<Account> accounts, String password) async {
  final salt = randomBytes(256), key = await pbkdf2(password, salt, 10000), groups = _groups(accounts);
  Future<String> lock(String text) async {
    final b = await seal(key, utf8.encode(text));
    return [b.sublist(12), salt, b.sublist(0, 12)].map(base64.encode).join(':');
  }

  return utf8.encode(_pretty(
      _twofas(accounts, groups, await lock(jsonEncode(_twofasServices(accounts, groups))), await lock(_twofasReference))));
}

Map<String, Object?> _bitwarden(List<Account> accounts) {
  final folders = _groups(accounts);
  return {
    'encrypted': false,
    'folders': [for (final f in folders.entries) {'id': f.value, 'name': f.key}],
    'items': [
      for (final a in accounts)
        {
          'id': _uuid(a.id),
          'organizationId': null,
          'folderId': a.tags.isEmpty ? null : folders[a.tags.first],
          'type': 1,
          'reprompt': 0,
          'name': a.title,
          'notes': a.note.isEmpty ? null : a.note,
          'favorite': a.pinned,
          'login': {
            'uris': <Object>[],
            'username': a.name,
            'password': null,
            'totp': a.type == OtpType.steam ? 'steam://${base32Encode(a.secret)}' : toOtpAuth(a),
          },
          'collectionIds': null,
        },
    ],
  };
}

/// "Password protected" của Bitwarden, PBKDF2 600.000 vòng như mặc định của họ.
Future<Uint8List> _lockBitwarden(List<Account> accounts, String password) async {
  const rounds = 600000;
  final salt = base64.encode(randomBytes(16)), base = await pbkdf2(password, utf8.encode(salt), rounds);
  Future<String> lock(String text) async {
    final iv = randomBytes(16);
    final box = await AesCbc.with256bits(macAlgorithm: MacAlgorithm.empty)
        .encrypt(utf8.encode(text), secretKey: SecretKey(hkdfExpand(base, 'enc')), nonce: iv);
    final mac = c.Hmac(c.sha256, hkdfExpand(base, 'mac')).convert([...iv, ...box.cipherText]).bytes;
    return '2.${base64.encode(iv)}|${base64.encode(box.cipherText)}|${base64.encode(mac)}';
  }

  return utf8.encode(_pretty({
    'encrypted': true,
    'passwordProtected': true,
    'salt': salt,
    'kdfType': 0,
    'kdfIterations': rounds,
    'encKeyValidation_DO_NOT_EDIT': await lock(_uuid()),
    'data': await lock(_pretty(_bitwarden(accounts))),
  }));
}

Map<String, Object?> _stratum(List<Account> accounts) {
  // Mã nhóm của họ là 8 chữ số hex.
  final ids = {for (final t in {for (final a in accounts) ...a.tags}) t: newId().substring(0, 8)};
  return {
    'Authenticators': [
      for (final (i, a) in accounts.indexed)
        {
          'Type': switch (a.type) { OtpType.hotp => 1, OtpType.totp => 2, OtpType.motp => 3, OtpType.steam => 4, OtpType.yandex => 5 },
          'Icon': null,
          'Issuer': a.title.isEmpty ? '-' : a.title,
          'Username': a.name,
          'Secret': _b32(a),
          'Pin': a.pin.isEmpty ? null : a.pin,
          'Algorithm': a.algorithm.index,
          'Digits': a.digits,
          'Period': a.period,
          'Counter': a.counter,
          'CopyCount': 0,
          'Ranking': i,
        },
    ],
    'Categories': [for (final (i, e) in ids.entries.indexed) {'Id': e.value, 'Name': e.key, 'Ranking': i}],
    'AuthenticatorCategories': [
      for (final a in accounts)
        for (final t in a.tags) {'CategoryId': ids[t], 'AuthenticatorSecret': _b32(a), 'Ranking': 0},
    ],
    'CustomIcons': <Object>[],
  };
}

Future<Uint8List> _lockStratum(List<Account> accounts, String password) async {
  final salt = randomBytes(16);
  final body = await seal(await stratumKey(password, salt), utf8.encode(jsonEncode(_stratum(accounts))));
  return Uint8List.fromList([...ascii.encode(stratumHeader), ...salt, ...body]);
}

List<Object?> _andOtp(List<Account> accounts) => [
      for (final a in accounts)
        {
          'secret': _b32(a),
          'issuer': a.issuer,
          'label': a.name,
          'digits': a.digits,
          'type': a.type.name.toUpperCase(),
          'algorithm': a.algorithm.label,
          'thumbnail': 'Default',
          'last_used': 0,
          'used_frequency': 0,
          if (a.type == OtpType.hotp) 'counter': a.counter else 'period': a.period,
          'tags': a.tags,
        },
    ];

Future<Uint8List> _lockAndOtp(List<Account> accounts, String password) async {
  final rounds = 140000 + Random.secure().nextInt(20001), salt = randomBytes(12);
  final body = await seal(await pbkdf2(password, salt, rounds, sha1: true), utf8.encode(jsonEncode(_andOtp(accounts))));
  return Uint8List.fromList([...(Uint8List(4)..buffer.asByteData().setUint32(0, rounds)), ...salt, ...body]);
}
