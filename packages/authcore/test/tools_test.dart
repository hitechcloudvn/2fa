import 'dart:convert';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

final _secret = Uint8List.fromList(utf8.encode('12345678901234567890'));
Account _acc({OtpType type = OtpType.totp, OtpAlgorithm algorithm = OtpAlgorithm.sha1, int digits = 6, int period = 30, int counter = 0}) =>
    Account(issuer: 'A', name: 'b', secret: _secret, type: type, algorithm: algorithm, digits: digits, period: period, counter: counter);

void main() {
  final now = DateTime.fromMillisecondsSinceEpoch(1800000010000);

  test('dò thiết lập từ một mã: chu kỳ, số chữ số, thuật toán, Steam, bộ đếm', () {
    for (final real in [
      _acc(),
      _acc(period: 60),
      _acc(digits: 8, algorithm: OtpAlgorithm.sha256),
      _acc(algorithm: OtpAlgorithm.sha512, period: 60),
      _acc(type: OtpType.steam),
    ]) {
      final found = findSettings(_acc(), generateCode(real, now), now);
      expect(found, hasLength(1), reason: '${real.type} ${real.algorithm} ${real.period}');
      expect(found.single.sameSecretAs(real), isTrue);
    }
    final counted = findSettings(_acc(), hotp(_secret, 7), now).single;
    expect([counted.type, counted.counter], [OtpType.hotp, 8]);
    expect(findSettings(_acc(), '000000', now), isEmpty);
    expect(findSettings(_acc(), 'abc', now), isEmpty);
    // Mã vừa đổi vẫn nhận.
    expect(findSettings(_acc(), generateCode(_acc(), now.subtract(const Duration(seconds: 30))), now), hasLength(1));
  });

  test('ước lượng mật khẩu: nêu đúng lý do, mật khẩu ngẫu nhiên thì mạnh', () {
    for (final weak in ['password', 'P@ssw0rd', '123456', 'qwertyuiop', 'aaaaaaaa', 'abcabcabc', 'anhyeuem123', '01012000', 'Minh1990']) {
      expect(estimatePassword(weak).bits, lessThan(32), reason: weak);
      expect(estimatePassword(weak).crackTime, CrackTime.instant, reason: weak);
    }
    expect(estimatePassword('P@ssw0rd').flaws, contains(PasswordFlaw.common));
    expect(estimatePassword('Mậtkhẩu').flaws, contains(PasswordFlaw.common));
    expect(estimatePassword('abcdefgh').flaws, contains(PasswordFlaw.sequence));
    expect(estimatePassword('qwertyuiop').flaws, isNotEmpty);
    expect(estimatePassword('zxcvbnm').flaws, contains(PasswordFlaw.keyboard));
    expect(estimatePassword('aaaaaaaa').flaws, contains(PasswordFlaw.repeated));
    expect(estimatePassword('25121999').flaws, containsAll([PasswordFlaw.date, PasswordFlaw.onlyDigits]));
    expect(estimatePassword('').bits, 0);
    for (var i = 0; i < 20; i++) {
      final r = estimatePassword(generatePassword(20, CharSet.values.toSet()));
      expect(r.crackTime, CrackTime.centuries);
    }
    expect(estimatePassword('a' * 100000).flaws, contains(PasswordFlaw.repeated), reason: 'không treo với đoạn dán rất dài');
  });

  test('tra mật khẩu bị lộ: chỉ gửi 5 ký tự băm', () async {
    final asked = <String>[];
    // SHA-1 của "password" là 5BAA61E4C9B93F3F0682250B6CF8331B7EE68FD8.
    final client = MockClient((r) async {
      asked.add('${r.url}');
      return http.Response('0018A45C4D1DEF81644B54AB7F969B88D65:0\r\n1E4C9B93F3F0682250B6CF8331B7EE68FD8:9545824\r\n', 200);
    });
    expect(await breachCount(client, 'password'), 9545824);
    expect(asked, ['https://api.pwnedpasswords.com/range/5BAA6']);
    expect(await breachCount(client, 'khác hẳn'), 0);
    expect(asked.last.split('/').last, hasLength(5));
    await expectLater(breachCount(MockClient((_) async => http.Response('', 503)), 'x'), throwsA(isA<http.ClientException>()));
  });

  test('PIN không ra dãy dễ đoán; tên đăng nhập gõ được ở mọi nơi; ký tự dễ nhầm chỉ có khi cho phép', () {
    for (final p in ['1111', '1234', '9876', '1212', '1999', '2512', '251299', '123123', '25121999', '7890']) {
      expect(isEasyPin(p), isTrue, reason: p);
    }
    expect(isEasyPin('8305'), isFalse);
    for (var i = 0; i < 200; i++) {
      expect(generatePin(6), matches(RegExp(r'^\d{6}$')));
      expect(isEasyPin(generatePin(4)), isFalse);
      expect(generateUsername(), matches(RegExp(r'^[a-z]{4,}[2-9]{2}$')));
    }
    final plain = [for (var i = 0; i < 50; i++) generatePassword(40, CharSet.values.toSet())].join();
    final full = [for (var i = 0; i < 50; i++) generatePassword(40, CharSet.values.toSet(), lookAlikes: true)].join();
    expect(plain, isNot(matches(RegExp('[0O1lI|]'))));
    expect(full, matches(RegExp('[0O1lI|]')));
  });

  test('mã dự phòng: tách từ mọi kiểu dán', () {
    List<String> parse(String s) => [for (final r in RecoveryCode.parse(s)) r.code];
    expect(parse('SAVE YOUR BACKUP CODES\nKeep these safe.\n1. 1234 5678   6. 8765 4321\n2. 1111 2222   7. 3333 4444'),
        ['1234 5678', '8765 4321', '1111 2222', '3333 4444']);
    expect(parse('1234 5678 8765 4321'), ['1234 5678', '8765 4321']);
    expect(parse('abcde-12345 fghij-67890\nklmno-13579'), ['abcde-12345', 'fghij-67890', 'klmno-13579']);
    expect(parse('1. abcd-1234 2. efgh-5678'), ['abcd-1234', 'efgh-5678']);
    expect(parse('[ ] a1b2c3d4\n[x] e5f6g7h8\n☐ i9j0k1l2'), ['a1b2c3d4', 'e5f6g7h8', 'i9j0k1l2']);
    expect(parse('ABCDEFGH, IJKLMNOP; abcdefgh'), ['ABCDEFGH', 'IJKLMNOP', 'abcdefgh']);
    // Cụm từ khôi phục không có số: giữ nguyên cả cụm.
    expect(parse('apple river stone cloud'), ['apple river stone cloud']);
    expect([for (final r in RecoveryCode.parse('1234 5678 8765 4321\nmã của An:', wholeLines: true)) r.code], ['1234 5678 8765 4321', 'mã của An:']);
  });

  test('sức khoẻ: mã dự phòng sắp hết và tài khoản bỏ lâu', () {
    Account a(String n, {int used = 0, int left = 0, int days = 0}) => Account(
        issuer: n,
        name: '',
        secret: _secret,
        lastUsed: days == 0 ? 0 : now.subtract(Duration(days: days)).millisecondsSinceEpoch,
        recovery: [for (var i = 0; i < used + left; i++) RecoveryCode('$n$i', used: i < used)]);
    final h = AccountHealth.of([a('hết', used: 3), a('gần hết', used: 8, left: 2), a('mới, ít mã', left: 1), a('đủ', used: 1, left: 9, days: 400), a('vừa dùng', left: 5, days: 3)], now: now);
    expect(h.withoutRecovery.map((x) => x.issuer), ['hết']);
    expect(h.lowRecovery.map((x) => x.issuer), ['gần hết']);
    expect(h.unused.map((x) => x.issuer), ['đủ']);
  });

  test('mã chuyển tài khoản hỏng luôn ra lỗi đọc được, không làm sập', () {
    String uri(List<int> b) => 'otpauth-migration://offline?data=${Uri.encodeComponent(base64.encode(b))}';
    // Trường 1 đáng lẽ là một khối dữ liệu mà lại là số; trường 3 đáng lẽ là số mà lại là khối.
    for (final bad in [uri([0x08, 0x01]), uri([0x1A, 0x01, 0x41]), 'otpauth-migration://offline?data=%', 'otpauth-migration://offline']) {
      expect(() => parseMigration(bad), throwsA(isA<FormatException>()), reason: bad);
    }
  });
}
