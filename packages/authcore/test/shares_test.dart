import 'package:authcore/authcore.dart';
import 'package:test/test.dart';

void main() {
  const password = 'mật khẩu sao lưu rất dài, có dấu 🔐';

  test('đủ mảnh bất kỳ thì ghép lại được, qua cả chữ lẫn QR', () {
    for (final (total, need) in [(2, 2), (3, 2), (5, 3), (10, 10)]) {
      final shares = splitPassword(password, total: total, need: need);
      expect(joinShares(shares.reversed.take(need)), password);
      expect(joinShares([for (final s in shares.take(need)) RecoveryShare.parse(s.text.toLowerCase())]), password);
      expect(joinShares([for (final s in shares) RecoveryShare.parse(s.uri)]), password);
      expect(shares.every((s) => RecoveryShare.looksLike(s.text) && RecoveryShare.looksLike(s.uri)), isTrue);
    }
    expect(joinShares(splitPassword('', total: 3, need: 2)), '');
  });

  test('thiếu mảnh, trùng mảnh, lẫn bộ, gõ sai đều báo lỗi', () {
    final a = splitPassword(password, total: 3, need: 3), b = splitPassword(password, total: 3, need: 3);
    expect(() => joinShares(a.take(2)), throwsFormatException);
    expect(() => joinShares([a[0], a[0], a[1]]), throwsFormatException);
    expect(() => joinShares([a[0], a[1], b[2]]), throwsFormatException);
    final t = a[0].text;
    expect(() => RecoveryShare.parse(t.replaceRange(9, 10, t[9] == 'A' ? 'B' : 'A')), throwsFormatException);
    expect(() => RecoveryShare.parse('xin chào'), throwsFormatException);
  });

  test('mảnh không lộ độ dài mật khẩu', () {
    expect(splitPassword('12345678', total: 2, need: 2).first.text.length,
        splitPassword('mật khẩu dài hơn', total: 2, need: 2).first.text.length);
  });

  test('mật khẩu ngẫu nhiên có đủ nhóm ký tự', () {
    for (var i = 0; i < 200; i++) {
      final p = generatePassword(8, CharSet.values.toSet());
      expect(p.length, 8);
      for (final s in CharSet.values) {
        expect(p.split('').any(s.chars.contains), isTrue);
      }
    }
    expect(generatePassword(12, {CharSet.digits}), matches(r'^[2-9]{12}$'));
    expect(generatePassphrase(5), matches(r'^[a-z]{2,12}(-[a-z]{2,12}){4}$'));
    expect({for (var i = 0; i < 200; i++) generatePassphrase(4)}, hasLength(200));
    expect(passphraseBits(4), 72);
    expect(passwordBits(20, CharSet.values.toSet()), greaterThan(120));
  });
}
