import 'dart:convert';

import 'package:authcore/authcore.dart';
import 'package:test/test.dart';

void main() {
  // Bộ số của Aegis (YAOTPTest), sinh từ ứng dụng Yandex Key thật.
  test('Mã Yandex khớp số liệu tham chiếu', () {
    for (final (pin, secret, seconds, code) in [
      ('5239', '6SB2IKNM6OBZPAVBVTOHDKS4FAAAAAAADFUTQMBTRY', 1641559648, 'umozdicq'),
      ('7586', 'LA2V6KMCGYMWWVEW64RNP3JA3IAAAAAAHTSG4HRZPI', 1581064020, 'oactmacq'),
      ('7586', 'LA2V6KMCGYMWWVEW64RNP3JA3IAAAAAAHTSG4HRZPI', 1581090810, 'wemdwrix'),
      ('5210481216086702', 'JBGSAU4G7IEZG6OY4UAXX62JU4AAAAAAHTSG4HRZPI', 1581091469, 'dfrpywob'),
      ('5210481216086702', 'JBGSAU4G7IEZG6OY4UAXX62JU4AAAAAAHTSG4HRZPI', 1581093059, 'vunyprpd'),
    ]) {
      final a = Account(issuer: 'Yandex', name: '', secret: base32Decode(secret), type: OtpType.yandex, pin: pin);
      expect(generateCode(a, DateTime.fromMillisecondsSinceEpoch(seconds * 1000)), code);
    }
  });

  test('Yandex và mOTP giữ nguyên PIN khi xuất rồi nhập lại', () async {
    final list = [
      Account(issuer: 'Yandex', name: 'an', secret: base32Decode('6SB2IKNM6OBZPAVBVTOHDKS4FAAAAAAADFUTQMBTRY'), type: OtpType.yandex, pin: '5239'),
      Account(issuer: 'VPN', name: 'an', secret: hexDecode('e3152afee62599c8'), type: OtpType.motp, pin: '12 34'),
    ];
    for (final text in [exportUriList(list), exportAegis(list)]) {
      final back = (await importBytes(utf8.encode(text))).accounts;
      expect([for (final a in back) (a.type, a.pin, a.title)], [(OtpType.yandex, '5239', 'Yandex'), (OtpType.motp, '12 34', 'VPN')]);
      for (var i = 0; i < 2; i++) {
        expect(back[i].sameSecretAs(list[i]), isTrue);
      }
    }
  });

  test('Loại mã lạ được báo, không làm hỏng cả tệp', () async {
    final db = exportAegis([
      Account(issuer: 'A', name: 'a', secret: base32Decode('JBSWY3DPEHPK3PXP')),
      Account(issuer: 'B', name: 'b', secret: base32Decode('JBSWY3DPEHPK3PXA')),
    ]).replaceFirst('"totp"', '"lạ"');
    final r = await importBytes(utf8.encode(db));
    expect([r.accounts.single.issuer, r.errors.single], ['B', contains('lạ')]);
  });

  test('Thông báo của lõi theo ngôn ngữ đang chọn', () {
    addTearDown(() => messageCatalog = null);
    String message() {
      try {
        checkPeriod(0);
        return '';
      } on FormatException catch (e) {
        return e.message;
      }
    }

    expect(message(), 'Chu kỳ không hợp lệ: 0');
    messageCatalog = const {};
    expect(message(), 'Invalid period: 0');
    messageCatalog = const {'Invalid period: {0}': 'Periodo no válido: {0}'};
    expect(message(), 'Periodo no válido: 0');
  });
}
