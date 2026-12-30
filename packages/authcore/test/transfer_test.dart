import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:test/test.dart';

const pw = 'mật khẩu 123', raw = 'JBSWY3DPEHPK3PXP';
Uint8List file(String n) => File('test/fixtures/$n').readAsBytesSync();
final secret = base32Decode(raw);
Uint8List bytes(Object json) => utf8.encode(jsonEncode(json));

Account acc(String issuer, {OtpType type = OtpType.totp, int seed = 1, int? digits, int? period, List<String> tags = const [], int updatedAt = 1000, String? id}) => Account(
    id: id, issuer: issuer, name: 'an', type: type, digits: digits, period: period, tags: tags, updatedAt: updatedAt,
    secret: Uint8List.fromList([seed, 2, 3, 4, 5, 6, 7, 8, 9, 200]));

void main() {
  group('KeePass', () {
    void verify(ImportResult r) {
      expect([r.source, r.errors], ['KeePass', isEmpty]);
      final m = {for (final a in r.accounts) a.issuer: a};
      expect(m.keys, unorderedEquals(['GitHub', 'Tray', 'Steam', 'KeeOtp & <Co>', 'Gốc', 'Đếm']), reason: 'bỏ thùng rác, bỏ mục không có mã');
      expect([m['GitHub']!.name, m['GitHub']!.tags, m['GitHub']!.secret], ['an', ['Công việc'], secret]);
      expect([m['Tray']!.digits, m['Tray']!.period, m['Steam']!.type], [8, 60, OtpType.steam]);
      expect([m['KeeOtp & <Co>']!.digits, m['KeeOtp & <Co>']!.algorithm], [8, OtpAlgorithm.sha256]);
      expect([m['Gốc']!.algorithm, m['Gốc']!.digits], [OtpAlgorithm.sha512, 8]);
      expect([m['Đếm']!.type, m['Đếm']!.counter], [OtpType.hotp, 5]);
      expect(jsonEncode([for (final a in r.accounts) a.toJson()]), isNot(contains('KHONG-DUOC-GIU')));
    }

    test('tệp XML', () async => verify(await importBytes(file('keepass.xml'))));
    test('thẳng cơ sở dữ liệu .kdbx', () async {
      final b = file('keepass.kdbx');
      await expectLater(importBytes(b), throwsA(isA<PasswordRequired>()));
      await expectLater(importBytes(b, password: 'sai'), throwsA(isA<WrongPasswordException>()));
      verify(await importBytes(b, password: pw));
    });
    test('tệp .kdbx cụt hoặc bị sửa: báo lỗi, không sập', () async {
      final b = file('keepass.kdbx');
      for (final cut in [13, 100, 300, b.length - 40]) {
        await expectLater(importBytes(b.sublist(0, cut), password: pw), throwsFormatException);
      }
      for (final at in [40, b.length - 60]) {
        await expectLater(importBytes(Uint8List.fromList(b)..[at] ^= 1, password: pw), throwsFormatException);
      }
    });
  });

  for (final f in ['stratum_encrypted.stratum', 'stratum_old.authpro']) {
    test('Stratum có mật khẩu: $f', () async {
      await expectLater(importBytes(file(f)), throwsA(isA<PasswordRequired>()));
      await expectLater(importBytes(file(f), password: 'sai'), throwsA(isA<WrongPasswordException>()));
      final r = await importBytes(file(f), password: pw);
      expect([r.source, r.accounts.single.issuer, r.accounts.single.tags], ['Stratum', 'GitHub', ['Công việc']]);
    });
  }

  group('trình quản lý mật khẩu', () {
    Map onePassword({int vaults = 1}) => {
          'accounts': [
            {
              'attrs': {'name': 'An'},
              'vaults': [
                for (var i = 0; i < vaults; i++)
                  {
                    'attrs': {'name': 'Két $i'},
                    'items': [
                      {
                        'favIndex': 1,
                        'state': 'active',
                        'overview': {'title': 'GitHub'},
                        'details': {
                          'loginFields': [
                            {'value': 'an@vidu.vn', 'designation': 'username'},
                            {'value': 'KHONG-DUOC-GIU', 'designation': 'password'},
                          ],
                          'sections': [
                            {
                              'fields': [
                                {'id': 'TOTP_1', 'value': {'totp': 'otpauth://totp/GitHub:an?secret=$raw&digits=8'}},
                                {'id': 'x', 'value': {'string': 'khác'}},
                              ],
                            },
                          ],
                        },
                      },
                      {'state': 'archived', 'overview': {'title': 'Cũ'}, 'details': {'sections': [{'fields': [{'value': {'totp': raw}}]}]}},
                    ],
                  },
              ],
            },
          ],
        };

    test('1Password .1pux', () async {
      final zip = writeZip({'export.attributes': bytes({}), 'export.data': bytes(onePassword()), 'files/anh.png': Uint8List(9)});
      final r = await importBytes(zip), a = r.accounts.single;
      expect([r.source, a.issuer, a.name, a.digits, a.pinned, a.tags], ['1Password', 'GitHub', 'an', 8, true, isEmpty]);
      expect(jsonEncode(a.toJson()), isNot(contains('KHONG-DUOC-GIU')));
      expect((await importBytes(bytes(onePassword(vaults: 2)))).accounts.map((a) => a.tags.single), ['Két 0', 'Két 1']);
    });
    test('Proton Pass: lấy cả mã trong ô thêm, bỏ mục trong thùng rác', () async {
      Map item(String name, int state) => {
            'state': state,
            'data': {
              'type': 'login',
              'metadata': {'name': name},
              'content': {'itemEmail': 'an@proton.me', 'itemUsername': '', 'totpUri': raw},
              'extraFields': [{'fieldName': 'mã 2', 'type': 'totp', 'data': {'totpUri': 'otpauth://totp/x?secret=MFRGGZDF'}}],
            },
          };
      final r = await importBytes(writeZip({'Proton Pass/data.json': bytes({'encrypted': false, 'vaults': {'a': {'name': 'P', 'items': [item('GitHub', 1), item('Đã xoá', 2)]}}})}));
      expect([r.source, r.accounts.length, r.accounts.first.issuer, r.accounts.first.name], ['Proton Pass', 2, 'GitHub', 'an@proton.me']);
    });
    test('Enpass', () async {
      final r = await importBytes(bytes({
        'folders': [{'uuid': 'f', 'title': 'Công việc'}],
        'items': [
          {
            'title': 'GitHub', 'favorite': 1, 'folders': ['f'],
            'fields': [{'type': 'username', 'value': ''}, {'type': 'email', 'value': 'an@vidu.vn'}, {'type': 'totp', 'value': raw}, {'type': 'totp', 'deleted': 1, 'value': 'CU'}],
          },
          {'title': 'Ghi chú', 'fields': <Object>[]},
        ],
      }));
      final a = r.accounts.single;
      expect([r.source, a.issuer, a.name, a.tags, a.pinned, a.secret], ['Enpass', 'GitHub', 'an@vidu.vn', ['Công việc'], true, secret]);
    });
    test('Keeper', () async {
      final r = await importBytes(bytes({
        'shared_folders': <Object>[],
        'records': [
          {'title': 'GitHub', 'login': 'an', r'custom_fields': {r'$oneTimeCode::1': 'otpauth://totp/x:y?secret=$raw', 'khác': '1'}, 'folders': [{'folder': r'Việc\Máy chủ'}]},
        ],
      }));
      expect([r.source, r.accounts.single.tags, r.accounts.single.secret], ['Keeper', ['Máy chủ'], secret]);
    });
    test('2FAuth', () async {
      final r = await importBytes(bytes({
        'app': '2fauth_v5.4.0', 'schema': 1,
        'data': [
          {'otp_type': 'hotp', 'account': 'an', 'service': 'GitHub', 'secret': raw, 'digits': 8, 'algorithm': 'sha256', 'period': null, 'counter': 7},
          {'otp_type': 'steamtotp', 'account': 'an', 'service': 'Steam', 'secret': raw, 'digits': 5, 'algorithm': 'sha1', 'period': 30, 'counter': null},
        ],
      }));
      expect([r.source, r.accounts.first.counter, r.accounts.first.digits, r.accounts.last.type], ['2FAuth', 7, 8, OtpType.steam]);
    });
    test('Dashlane: tệp ZIP có credentials.csv, bỏ qua các tệp CSV không có mã', () async {
      final r = await importBytes(writeZip({
        'securenotes.csv': utf8.encode('title,note\na,b\n'),
        'credentials.csv': utf8.encode('username,username2,username3,title,password,note,url,category,otpUrl\nan,,,GitHub,mk,,https://github.com,,$raw\n'),
      }));
      expect([r.accounts.single.issuer, r.accounts.single.name, r.errors], ['GitHub', 'an', isEmpty]);
      final old = await importText('username,title,password,otpSecret\nan,GitHub,mk,$raw\n');
      expect(old.accounts.single.secret, secret);
    });
    test('ZIP hỏng, có mật khẩu hoặc bung ra quá lớn đều bị từ chối', () async {
      final good = writeZip({'a.txt': utf8.encode('otpauth://totp/x?secret=$raw')});
      expect((await importBytes(good)).accounts, hasLength(1));
      for (var cut = 4; cut < good.length; cut += 7) {
        await expectLater(importBytes(good.sublist(0, cut)), throwsFormatException);
      }
      // 70 MB số 0 nén lại chỉ còn vài chục KB: sửa thẳng tệp ZIP để khai báo kiểu nén 8.
      final packed = Uint8List.fromList(ZLibEncoder(raw: true).convert(Uint8List(70 << 20)));
      final bomb = writeZip({'a.txt': packed});
      final d = ByteData.sublistView(bomb);
      for (var i = 0; i < bomb.length - 4; i++) {
        if (d.getUint32(i, Endian.little) == 0x02014b50) d.setUint16(i + 10, 8, Endian.little);
      }
      await expectLater(importBytes(bomb), throwsFormatException);
    });
  });

  group('xuất sang ứng dụng khác', () {
    final all = [
      acc('GitHub, "Inc"', tags: ['Công việc', 'Quan trọng']),
      acc('Ngân hàng', seed: 2, type: OtpType.hotp).copyWith(counter: 9),
      acc('Steam', seed: 3, type: OtpType.steam),
      acc('mOTP', seed: 4, type: OtpType.motp).copyWith(pin: '1234'),
      acc('Yandex', seed: 5, type: OtpType.yandex).copyWith(pin: '1234'),
      acc('Lạ', seed: 6, digits: 7, period: 45),
    ];
    for (final target in ExportTarget.values) {
      for (final lock in [false, if (target.locks) true]) {
        test('${target.name}${lock ? ' có mật khẩu' : ''}: nhập lại ra đúng mã', () async {
          final (fit, left) = target.split(all);
          expect(fit.length + left.length, all.length);
          final b = await buildExport(target, all, password: lock ? pw : null);
          if (lock) {
            expect(utf8.decode(b, allowMalformed: true), isNot(contains('GitHub')));
            await expectLater(importBytes(b), throwsA(isA<PasswordRequired>()));
            await expectLater(importBytes(b, password: 'sai'), throwsA(isA<WrongPasswordException>()));
          }
          final r = await importBytes(b, password: lock ? pw : null), now = DateTime(2026, 7, 1);
          expect(r.errors, isEmpty);
          expect(r.accounts.map((a) => (a.issuer, a.name, a.type, generateCode(a, now))), fit.map((a) => (a.issuer, a.name, a.type, generateCode(a, now))));
          if (target != ExportTarget.uris) expect(r.accounts.first.tags, contains('Công việc'));
        });
      }
    }
    test('mục mà ứng dụng kia không đọc được thì bỏ lại và nêu tên', () {
      expect(ExportTarget.bitwarden.split(all).$2.map((a) => a.issuer), ['Ngân hàng', 'mOTP', 'Yandex']);
      expect(ExportTarget.twofas.split(all).$2.map((a) => a.issuer), ['mOTP', 'Yandex', 'Lạ']);
      expect(ExportTarget.stratum.split([acc('A'), acc('B')]).$2.map((a) => a.issuer), ['B'], reason: 'trùng khoá');
      expect(ExportTarget.aegis.split(all).$2, isEmpty);
    });
    test('đọc được khoá mOTP trong tệp Aegis do bản 1.5.0 xuất, và của chính Aegis', () async {
      for (final text in ['0102030405060708', 'AEBAGBAFAYDQQ']) {
        final r = await importBytes(bytes({
          'version': 1, 'header': {'slots': null, 'params': null},
          'db': {'version': 3, 'entries': [{'type': 'motp', 'name': 'a', 'issuer': 'b', 'info': {'secret': text, 'algo': 'MD5', 'digits': 6, 'period': 10, 'pin': '1234'}}]},
        }));
        expect(hexEncode(r.accounts.single.secret), '0102030405060708');
      }
    });
  });

  test('so bản sao lưu với kho', () {
    final gone = acc('Mất', seed: 1), trashed = acc('Rác', seed: 2), older = acc('Cũ', seed: 3), newer = acc('Mới', seed: 4);
    final same = acc('Giống', seed: 5), twin = acc('Song sinh', seed: 6), purged = acc('Xoá hẳn', seed: 7);
    final vault = [
      trashed.copyWith(deletedAt: () => 5000, updatedAt: 5000),
      older.copyWith(issuer: 'Cũ đã sửa', updatedAt: 9000),
      newer.copyWith(tags: ['x'], updatedAt: 500),
      same.copyWith(order: 9, updatedAt: 7000),
      twin.copyWith(id: newId(), issuer: 'Tên khác'),
      purged.tombstone(),
    ];
    final r = compareBackup(vault, [gone, trashed, older, newer, same, twin, purged, acc('Đã xoá trong tệp', seed: 8).tombstone()]);
    expect({for (final e in r) e.backup.issuer: e.diff}, {
      'Mất': BackupDiff.missing, 'Rác': BackupDiff.trashed, 'Cũ': BackupDiff.older, 'Mới': BackupDiff.newer,
      'Giống': BackupDiff.same, 'Song sinh': BackupDiff.twin, 'Xoá hẳn': BackupDiff.missing,
    });
    expect([r[2].changes, r[3].changes], [{'issuer'}, {'tags'}]);
    // Chọn bản cũ thì bản cũ phải thắng, dù kho sửa sau.
    final merged = mergeAccounts(vault, [r[2].chosen]);
    expect(merged.firstWhere((a) => a.id == older.id).issuer, 'Cũ');
  });

  test('mức suy khoá mạnh hơn cho tệp sao lưu vẫn nằm trong giới hạn của bản 1.x', () async {
    final k = Kdf.strong();
    // Các số này là trần của Kdf.fromJson từ bản 1.0 tới 1.5.0. Vượt qua là bản cũ không mở được bản sao lưu.
    expect(k.memory <= 131072 && k.iterations <= 4, isTrue);
    expect(k.lanes, 1, reason: 'bản cũ có thể sập khi mở tệp nhiều làn');
    expect(k.memory * k.iterations, greaterThan(Kdf.fresh().memory * Kdf.fresh().iterations));
    final b = await BackupEnvelope.encrypt([acc('A')], await DerivedKey.create(pw, k));
    expect((await BackupEnvelope.decrypt(b, pw)).$1.single.issuer, 'A');
  });
}
