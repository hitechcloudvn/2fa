import 'dart:convert';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:test/test.dart';

Uint8List ascii20(int n) => Uint8List.fromList(utf8.encode(('1234567890' * 7).substring(0, n)));
DateTime at(int s) => DateTime.fromMillisecondsSinceEpoch(s * 1000);
Account acc({OtpType type = OtpType.totp, OtpAlgorithm alg = OtpAlgorithm.sha1, int n = 20, int? digits, int counter = 0, int? period}) =>
    Account(issuer: 'A', name: 'b', secret: ascii20(n), type: type, algorithm: alg, digits: digits, counter: counter, period: period);

void main() {
  test('HOTP theo RFC 4226 phụ lục D', () {
    const want = ['755224', '287082', '359152', '969429', '338314', '254676', '287922', '162583', '399871', '520489'];
    for (var i = 0; i < 10; i++) {
      expect(hotp(ascii20(20), i), want[i]);
    }
  });

  test('TOTP theo RFC 6238 phụ lục B', () {
    const times = [59, 1111111109, 1111111111, 1234567890, 2000000000, 20000000000];
    const want = {
      OtpAlgorithm.sha1: (20, ['94287082', '07081804', '14050471', '89005924', '69279037', '65353130']),
      OtpAlgorithm.sha256: (32, ['46119246', '68084774', '67062674', '91819424', '90698825', '77737706']),
      OtpAlgorithm.sha512: (64, ['90693936', '25091201', '99943326', '93441116', '38618901', '47863826']),
    };
    want.forEach((alg, v) {
      for (var i = 0; i < times.length; i++) {
        expect(generateCode(acc(alg: alg, n: v.$1, digits: 8), at(times[i])), v.$2[i], reason: '$alg ${times[i]}');
      }
    });
  });

  test('Steam Guard ra 5 ký tự trong bảng chữ riêng', () {
    final code = generateCode(acc(type: OtpType.steam), at(1111111109));
    expect(code, matches(RegExp(r'^[23456789BCDFGHJKMNPQRTVWXY]{5}$')));
    // Cùng khoá và giờ với vector RFC: giá trị 31 bit trước khi rút gọn phải khớp.
    var v = int.parse(hotp(ascii20(20), 1111111109 ~/ 30, digits: 10));
    var want = '';
    for (var i = 0; i < 5; i++) {
      want += '23456789BCDFGHJKMNPQRTVWXY'[v % 26];
      v ~/= 26;
    }
    expect(code, want);
  });

  test('thời gian còn lại', () {
    expect(remaining(acc(), at(59)), const Duration(seconds: 1));
    expect(remaining(acc(), at(60)), const Duration(seconds: 30));
  });

  test('Base32: khoảng trắng, chữ thường, ký tự sai', () {
    expect(base32Decode('jbsw y3dp-ehpk 3pxp=='), base32Decode('JBSWY3DPEHPK3PXP'));
    expect(utf8.decode(base32Decode('MZXW6YTBOI')), 'foobar');
    expect(base32Encode(utf8.encode('foobar')), 'MZXW6YTBOI');
    expect(() => base32Decode('ABC1'), throwsFormatException);
  });

  group('otpauth', () {
    test('đủ tham số', () {
      final a = parseOtpAuth('otpauth://totp/HiTechCloud%20VPN:an%40x.vn?secret=JBSWY3DPEHPK3PXP&issuer=HiTechCloud%20VPN&algorithm=SHA256&digits=8&period=60');
      expect([a.issuer, a.name, a.algorithm, a.digits, a.period],
          ['HiTechCloud VPN', 'an@x.vn', OtpAlgorithm.sha256, 8, 60]);
    });
    test('thiếu issuer thì lấy từ nhãn, dấu + giữ nguyên', () {
      final a = parseOtpAuth('otpauth://totp/GitHub:an+dev@x.vn?secret=JBSWY3DPEHPK3PXP');
      expect([a.issuer, a.name], ['GitHub', 'an+dev@x.vn']);
    });
    test('khứ hồi mọi loại', () {
      for (final t in OtpType.values) {
        final a = Account(issuer: 'Nhà & Cung/cấp', name: 'a b:c?', secret: ascii20(20), type: t, counter: t == OtpType.hotp ? 5 : 0);
        final b = parseOtpAuth(toOtpAuth(a));
        expect([b.issuer, b.name, b.type, b.counter, b.secret], [a.issuer, a.name, a.type, a.counter, a.secret]);
      }
    });
    test('từ chối dữ liệu sai', () {
      for (final s in [
        'https://hitechcloud.vn',
        'otpauth://totp/x',
        'otpauth://totp/x?secret=',
        'otpauth://totp/x?secret=JBSWY3DP&digits=99',
        'otpauth://totp/x?secret=JBSWY3DP&period=0',
        'otpauth://totp/x?secret=JBSWY3DP&algorithm=SHA3',
        'otpauth://totp/x?secret=JBSWY3DP&digits=abc',
      ]) {
        expect(() => parseOtpAuth(s), throwsFormatException, reason: s);
      }
    });
  });

  group('chuyển tài khoản Google Authenticator', () {
    test('mã mẫu do bên khác tạo', () {
      final b = parseMigration('otpauth-migration://offline?data=CjEKCkhlbGxvId6tvu8SGEV4YW1wbGU6YWxpY2VAZ29vZ2xlLmNvbRoHRXhhbXBsZTAC');
      final a = b.accounts.single;
      expect([base32Encode(a.secret), a.issuer, a.name, a.type], ['JBSWY3DPEHPK3PXP', 'Example', 'alice@google.com', OtpType.totp]);
    });
    test('khứ hồi 25 tài khoản qua 3 mã, có cả HOTP và SHA512', () {
      final list = [
        for (var i = 0; i < 24; i++) Account(issuer: 'Dịch vụ $i', name: 'u$i', secret: ascii20(10 + i), digits: i.isEven ? 6 : 8, algorithm: OtpAlgorithm.values[i % 3]),
        acc(type: OtpType.hotp, counter: 300),
        acc(type: OtpType.steam),
        acc(period: 60),
      ];
      final codes = buildMigration(list);
      expect(codes, hasLength(3));
      final batches = codes.map(parseMigration).toList();
      expect(batches.map((b) => b.batchId).toSet(), hasLength(1));
      expect(batches.map((b) => b.index), [0, 1, 2]);
      final back = batches.expand((b) => b.accounts).toList();
      expect(back, hasLength(25));
      for (var i = 0; i < 25; i++) {
        expect([back[i].issuer, back[i].name, back[i].counter], [list[i].issuer, list[i].name, list[i].counter]);
        expect(back[i].sameSecretAs(list[i]), isTrue);
      }
    });
    test('dữ liệu cụt không làm sập', () {
      expect(() => parseMigration('otpauth-migration://offline?data=CjEKCkhlbGxv'), throwsFormatException);
    });
  });
}
