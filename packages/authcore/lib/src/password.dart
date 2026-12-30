import 'dart:math';

final _random = Random.secure();

/// Nhóm ký tự của mật khẩu ngẫu nhiên. Bỏ những ký tự dễ nhìn nhầm: 0 O o 1 l I |.
enum CharSet {
  lower('abcdefghijkmnpqrstuvwxyz'),
  upper('ABCDEFGHJKLMNPQRSTUVWXYZ'),
  digits('23456789'),
  symbols('!@#\$%^&*()-_=+[]{};:,.?');

  const CharSet(this.chars);
  final String chars;
}

/// Mật khẩu ngẫu nhiên, có ít nhất một ký tự của mỗi nhóm đã chọn.
String generatePassword(int length, Set<CharSet> sets) {
  if (sets.isEmpty || length < sets.length) throw ArgumentError('length $length, sets $sets');
  final all = sets.map((s) => s.chars).join();
  // Bốc lại từ đầu tới khi đủ nhóm, để mọi mật khẩu hợp lệ có xác suất như nhau.
  while (true) {
    final p = String.fromCharCodes([for (var i = 0; i < length; i++) all.codeUnitAt(_random.nextInt(all.length))]);
    if (sets.every((s) => p.split('').any(s.chars.contains))) return p;
  }
}

/// Số bit ngẫu nhiên, để đánh giá độ mạnh.
double passwordBits(int length, Set<CharSet> sets) =>
    length * log(sets.fold(0, (n, s) => n + s.chars.length)) / ln2;

const _onsets = [
  'b', 'ch', 'd', 'g', 'h', 'k', 'l', 'm', 'n', 'nh', 'ph', 'r', 's', 't', 'th', 'tr', 'v', 'x', //
];
const _rimes = [
  'a', 'ai', 'am', 'an', 'ang', 'anh', 'ao', 'ap', 'at', 'e', 'em', 'en', 'eo', 'i', 'im', 'in', //
  'inh', 'o', 'oa', 'oi', 'om', 'on', 'ong', 'u', 'ui', 'um', 'un', 'ung', 'uong', 'uot',
];
// Âm tiết khó nghe khi bỏ dấu.
const _avoid = {'lon', 'du', 'dam'};
final _syllables = [
  for (final o in _onsets)
    for (final r in _rimes)
      if (!_avoid.contains('$o$r')) '$o$r',
];

/// Cụm từ đọc được, gõ được trên mọi bàn phím. Mỗi từ ghép từ hai âm tiết ngẫu nhiên, không tra từ điển được.
String generatePassphrase(int words) => [
      for (var i = 0; i < words; i++)
        _syllables[_random.nextInt(_syllables.length)] + _syllables[_random.nextInt(_syllables.length)],
    ].join('-');

/// Hơn 18 bit mỗi từ, đã trừ phần nhỏ các cặp âm tiết ghép ra cùng một chữ.
double passphraseBits(int words) => words * 18;
