import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:test/test.dart';

const pw = 'mật khẩu 123';
Uint8List file(String n) => File('test/fixtures/$n').readAsBytesSync();
final secret = base32Decode('JBSWY3DPEHPK3PXP');

void main() {
  void check(String name, String source, void Function(ImportResult) verify, {bool locked = false}) {
    test(name, () async {
      if (locked) {
        await expectLater(importBytes(file(name)), throwsA(isA<PasswordRequired>()));
        await expectLater(importBytes(file(name), password: 'sai'), throwsA(isA<WrongPasswordException>()));
      }
      final r = await importBytes(file(name), password: locked ? pw : null);
      expect(r.source, source);
      expect(r.accounts.every((a) => base64.encode(a.secret) == base64.encode(secret)), isTrue);
      verify(r);
    });
  }

  void github(ImportResult r, {List<String> tags = const []}) {
    final a = r.accounts.first;
    expect(a.issuer, 'GitHub');
    expect(a.name, startsWith('an'));
    expect(a.tags, tags);
  }

  for (final (f, locked) in [('aegis_plain.json', false), ('aegis_encrypted.json', true)]) {
    check(f, 'Aegis', locked: locked, (r) {
      github(r, tags: ['Công việc']);
      final [a, b, c, d] = r.accounts;
      expect([a.algorithm, a.digits, a.period, a.pinned, a.note], [OtpAlgorithm.sha256, 8, 60, true, 'ghi chú']);
      expect([b.type, b.counter, c.type], [OtpType.hotp, 7, OtpType.steam]);
      expect([d.type, r.errors], [OtpType.yandex, isEmpty]);
    });
  }
  for (final (f, locked) in [('2fas_plain.2fas', false), ('2fas_encrypted.2fas', true)]) {
    check(f, '2FAS', locked: locked, (r) {
      github(r, tags: ['Công việc']);
      expect(r.accounts[1].issuer, 'Tự nhập');
    });
  }
  check('ente_plain.txt', 'otpauth', (r) => expect(r.accounts, hasLength(2)));
  check('ente_encrypted.txt', 'Ente Auth', locked: true, (r) {
    github(r, tags: ['Công việc']);
    expect([r.accounts[0].pinned, r.accounts[0].note, r.accounts[1].type], [true, 'hi', OtpType.steam]);
  });
  for (final (f, locked) in [
    ('bitwarden_plain.json', false),
    ('bitwarden_encrypted_0.json', true),
    ('bitwarden_encrypted_1.json', true),
  ]) {
    check(f, 'Bitwarden', locked: locked, (r) {
      github(r, tags: ['Công việc']);
      expect(r.accounts.map((a) => a.issuer), ['GitHub', 'Raw', 'Steam']);
      expect(r.accounts[2].type, OtpType.steam);
      expect(jsonEncode([for (final a in r.accounts) a.toJson()]), isNot(contains('KHONG-DUOC-GIU')));
    });
  }
  for (final (f, locked) in [('andotp_plain.json', false), ('andotp_encrypted.json.aes', true)]) {
    check(f, 'andOTP', locked: locked, (r) {
      github(r, tags: ['Công việc']);
      expect([r.accounts[1].type, r.accounts[1].counter], [OtpType.hotp, 3]);
    });
  }
  check('raivo.json', 'Raivo OTP', github);
  check('lastpass.json', 'LastPass Authenticator', github);
  check('proton.json', 'Proton Authenticator', github);
  check('stratum.json', 'Stratum', (r) => github(r, tags: ['Công việc']));
  check('freeotp_plus.json', 'FreeOTP+', github);
  check('apple.csv', 'CSV', github);
  check('PhoneFactor', 'Microsoft Authenticator', (r) {
    expect(r.accounts, hasLength(61));
    final a = r.accounts.first;
    expect([a.issuer, a.name, a.digits], ['Microsoft', 'an@outlook.com', 8]);
    expect(r.accounts.last.issuer, 'GitHub 59');
    expect(r.errors.single, contains('Công ty'));
  });
  check('google.db', 'Google Authenticator', (r) {
    github(r);
    expect([r.accounts[1].type, r.accounts[1].counter], [OtpType.hotp, 9]);
  });

  test('tự nhập lại các tệp mình xuất ra', () async {
    final list = [
      for (final t in OtpType.values)
        Account(issuer: 'I ${t.name}', name: 'n', secret: secret, type: t, counter: t == OtpType.hotp ? 4 : 0),
    ];
    for (final text in [exportUriList(list), exportAegis(list)]) {
      final r = await importText(text);
      expect(r.errors, isEmpty);
      expect(r.accounts.map((a) => (a.issuer, a.type, a.counter)), list.map((a) => (a.issuer, a.type, a.counter)));
    }
  });

  test('tệp lạ và tệp hỏng báo lỗi rõ ràng, không sập', () async {
    for (final b in [
      utf8.encode(''),
      utf8.encode('xin chào'),
      utf8.encode('{"a":1}'),
      utf8.encode('{"header":{},"db":{}}'),
      utf8.encode('[1,2]'),
      utf8.encode('[{"secret":1}'),
      utf8.encode('{"accounts":[5]}'),
      Uint8List.fromList(List.generate(300, (i) => 255 - i % 90)),
      file('PhoneFactor').sublist(0, 2000),
      file('google.db').sublist(0, 4096),
    ]) {
      await expectLater(importBytes(Uint8List.fromList(b)), throwsFormatException);
    }
  });
}
