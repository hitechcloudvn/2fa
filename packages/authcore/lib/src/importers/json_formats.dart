import '../account.dart';
import '../base32.dart';
import '../messages.dart';
import '../otp.dart';
import '../otpauth_uri.dart';
import 'importer.dart';

String _s(Object? v) => v?.toString().trim() ?? '';

int _i(Object? v, int fallback) => switch (v) {
      null || '' => fallback,
      final num n => n.toInt(),
      _ => int.tryParse('$v') ?? (throw FormatException(tr('Không phải số: {0}', 'Not a number: {0}', [v]))),
    };

OtpAlgorithm _alg(Object? v) => _s(v).isEmpty
    ? OtpAlgorithm.sha1
    : OtpAlgorithm.tryParse(_s(v)) ?? (throw FormatException(tr('Thuật toán không được hỗ trợ: {0}', 'Unsupported algorithm: {0}', [v])));

OtpType _type(Object? v) =>
    OtpType.values.asNameMap()[_s(v).toLowerCase()] ??
    (throw FormatException(tr('Loại mã không được hỗ trợ: {0}', 'Unsupported code type: {0}', [v])));

Account _make({
  required Object? issuer,
  required Object? name,
  required Object? secret,
  Object? type = 'totp',
  Object? algorithm,
  Object? digits,
  Object? period,
  Object? counter,
  Object? note,
  Object? pin,
  List<String> tags = const [],
  bool pinned = false,
}) {
  final t = _type(type);
  var issuerText = _s(issuer), nameText = _s(name);
  if (issuerText.isEmpty && nameText.contains(':')) {
    issuerText = nameText.split(':').first.trim();
    nameText = nameText.substring(nameText.indexOf(':') + 1).trim();
  }
  return Account(
    issuer: issuerText,
    name: nameText,
    secret: t == OtpType.motp ? hexDecode(_s(secret)) : base32Decode(_s(secret)),
    type: t,
    algorithm: t == OtpType.motp ? OtpAlgorithm.sha1 : _alg(algorithm),
    digits: checkDigits(_i(digits, 6)),
    period: checkPeriod(_i(period, 30)),
    counter: _i(counter, 0),
    note: _s(note),
    pin: _s(pin),
    tags: tags,
    pinned: pinned,
  );
}

ImportResult importAegis(Map db) {
  final c = ImportCollector();
  final groups = {
    for (final g in db['groups'] as List? ?? const []) (g as Map)['uuid']: _s(g['name'])
  };
  for (final e in db['entries'] as List) {
    e as Map;
    final info = e['info'] as Map;
    // Aegis ghi khoá mOTP bằng Base32, còn lõi đọc mOTP dạng hex. Bản 1.5.0 trở về trước của chính ứng dụng này lại xuất ra hex chữ thường.
    Object? secret() {
      final text = _s(info['secret']);
      return e['type'] != 'motp' || RegExp(r'^[0-9a-f]+$').hasMatch(text) ? text : hexEncode(base32Decode(text));
    }

    c.add(
        '${_s(e['issuer'])} ${_s(e['name'])}',
        () => _make(
              issuer: e['issuer'],
              name: e['name'],
              secret: secret(),
              type: e['type'],
              algorithm: info['algo'],
              digits: info['digits'],
              period: info['period'],
              counter: info['counter'],
              note: e['note'],
              pin: info['pin'],
              pinned: e['favorite'] == true,
              tags: [
                for (final id in e['groups'] as List? ?? const []) ?groups[id],
                if (e['group'] != null) _s(e['group']),
              ],
            ));
  }
  return c.finish('Aegis');
}

ImportResult import2fas(List services, List groups) {
  final c = ImportCollector();
  final names = {for (final g in groups) (g as Map)['id']: _s(g['name'])};
  for (final s in services) {
    s as Map;
    final otp = s['otp'] as Map? ?? const {};
    c.add(
        _s(s['name']),
        () => _make(
              issuer: _s(otp['issuer']).isNotEmpty ? otp['issuer'] : s['name'],
              name: _s(otp['account']).isNotEmpty ? otp['account'] : otp['label'],
              secret: s['secret'],
              type: otp['tokenType'] ?? s['type'] ?? 'totp',
              algorithm: otp['algorithm'],
              digits: otp['digits'],
              period: otp['period'],
              counter: otp['counter'],
              tags: [?names[s['groupId']]],
            ));
  }
  return c.finish('2FAS');
}

ImportResult importBitwarden(Map j) {
  final c = ImportCollector();
  final folders = {for (final f in j['folders'] as List? ?? const []) (f as Map)['id']: _s(f['name'])};
  for (final item in j['items'] as List) {
    item as Map;
    final login = item['login'] as Map? ?? const {};
    final totp = _s(login['totp']);
    if (totp.isEmpty) continue;
    c.add(
        _s(item['name']),
        () => accountFromTotpField(totp, issuer: _s(item['name']), name: _s(login['username']))
            .copyWith(pinned: item['favorite'] == true, tags: [?folders[item['folderId']]]));
  }
  return c.finish('Bitwarden');
}

/// Trường TOTP của trình quản lý mật khẩu: có thể là địa chỉ đầy đủ hoặc chỉ có khoá.
Account accountFromTotpField(String totp, {required String issuer, required String name}) {
  if (!totp.contains('://')) return _make(issuer: issuer, name: name, secret: totp);
  final a = parseOtpAuth(totp);
  return a.copyWith(
      issuer: a.issuer.isEmpty || a.type == OtpType.steam ? issuer : a.issuer,
      name: a.name.isEmpty ? name : a.name);
}

ImportResult importAndOtp(List list) {
  final c = ImportCollector();
  for (final e in list) {
    e as Map;
    c.add(
        _s(e['label']),
        () => _make(
              issuer: e['issuer'],
              name: e['label'],
              secret: e['secret'],
              type: e['type'],
              algorithm: e['algorithm'],
              digits: e['digits'],
              period: e['period'],
              counter: e['counter'],
              tags: (e['tags'] as List? ?? const []).cast<String>(),
            ));
  }
  return c.finish('andOTP');
}

ImportResult importRaivo(List list) {
  final c = ImportCollector();
  for (final e in list) {
    e as Map;
    c.add(
        _s(e['issuer']),
        () => _make(
              issuer: e['issuer'],
              name: e['account'],
              secret: e['secret'],
              type: e['kind'],
              algorithm: e['algorithm'],
              digits: e['digits'],
              period: e['timer'],
              counter: e['counter'],
              pinned: _s(e['pinned']) == 'true',
            ));
  }
  return c.finish('Raivo OTP');
}

ImportResult importLastPass(Map j) {
  final c = ImportCollector();
  for (final e in j['accounts'] as List) {
    e as Map;
    c.add(
        _s(e['issuerName']),
        () => _make(
              issuer: _s(e['issuerName']).isNotEmpty ? e['issuerName'] : e['originalIssuerName'],
              name: _s(e['userName']).isNotEmpty ? e['userName'] : e['originalUserName'],
              secret: e['secret'],
              algorithm: e['algorithm'],
              digits: e['digits'],
              period: e['timeStep'],
              pinned: e['isFavorite'] == true,
            ));
  }
  return c.finish('LastPass Authenticator');
}

ImportResult importProton(Map j) {
  final c = ImportCollector();
  for (final e in j['entries'] as List) {
    e as Map;
    final content = e['content'] as Map;
    c.add(_s(content['name']), () {
      final a = parseOtpAuth(_s(content['uri']));
      return a.copyWith(name: a.name.isEmpty ? _s(content['name']) : null, note: _s(e['note']));
    });
  }
  return c.finish('Proton Authenticator');
}

ImportResult importStratum(Map j) {
  final c = ImportCollector();
  final names = {for (final x in j['Categories'] as List? ?? const []) (x as Map)['Id']: _s(x['Name'])};
  final tags = <String, List<String>>{};
  for (final x in j['AuthenticatorCategories'] as List? ?? const []) {
    final name = names[(x as Map)['CategoryId']];
    if (name != null) tags.putIfAbsent(_s(x['AuthenticatorSecret']), () => []).add(name);
  }
  for (final e in j['Authenticators'] as List) {
    e as Map;
    c.add(
        _s(e['Issuer']),
        () => _make(
              issuer: e['Issuer'],
              name: e['Username'],
              secret: e['Secret'],
              type: switch (e['Type']) {
                1 => 'hotp',
                2 => 'totp',
                3 => 'motp',
                4 => 'steam',
                5 => 'yandex',
                _ => throw FormatException(tr('Loại mã không được hỗ trợ', 'Unsupported code type')),
              },
              algorithm: switch (e['Algorithm']) { 1 => 'SHA256', 2 => 'SHA512', _ => 'SHA1' },
              digits: e['Digits'],
              period: e['Period'],
              counter: e['Counter'],
              pin: e['Pin'],
              tags: tags[_s(e['Secret'])] ?? const [],
            ));
  }
  return c.finish('Stratum');
}

/// 2FAuth, `schema` 1: https://docs.2fauth.app.
ImportResult import2FAuth(Map j) {
  final c = ImportCollector();
  for (final e in j['data'] as List) {
    e as Map;
    c.add(
        '${_s(e['service'])} ${_s(e['account'])}',
        () => _make(
              issuer: e['service'],
              name: e['account'],
              secret: e['secret'],
              type: _s(e['otp_type']) == 'steamtotp' ? 'steam' : e['otp_type'],
              algorithm: e['algorithm'],
              digits: e['digits'],
              period: e['period'],
              counter: e['counter'],
            ));
  }
  return c.finish('2FAuth');
}

ImportResult importFreeOtp(Map j) {
  final c = ImportCollector();
  for (final e in j['tokens'] as List) {
    e as Map;
    c.add(
        _s(e['label']),
        () => _make(
              issuer: _s(e['issuerExt']).isNotEmpty ? e['issuerExt'] : e['issuerInt'],
              name: e['label'],
              // FreeOTP lưu khoá thành mảng byte có dấu.
              secret: base32Encode([for (final b in e['secret'] as List) (b as int) & 0xFF]),
              type: e['type'],
              algorithm: e['algo'],
              digits: e['digits'],
              period: e['period'],
              counter: e['counter'],
            ));
  }
  return c.finish('FreeOTP+');
}
