import 'dart:math';

final _random = Random.secure();

/// Nhóm ký tự của mật khẩu ngẫu nhiên. [chars] bỏ những ký tự dễ nhìn nhầm: 0 O o 1 l I |, [all] thì đủ.
enum CharSet {
  lower('abcdefghijkmnpqrstuvwxyz', 'lo'),
  upper('ABCDEFGHJKLMNPQRSTUVWXYZ', 'IO'),
  digits('23456789', '01'),
  symbols('!@#\$%^&*()-_=+[]{};:,.?', '|');

  const CharSet(this.chars, this._lookAlikes);
  final String chars, _lookAlikes;
  String get all => chars + _lookAlikes;
  String of({required bool lookAlikes}) => lookAlikes ? all : chars;
}

/// Mật khẩu ngẫu nhiên, có ít nhất một ký tự của mỗi nhóm đã chọn. [lookAlikes] cho dùng cả ký tự dễ nhìn nhầm.
String generatePassword(int length, Set<CharSet> sets, {bool lookAlikes = false}) {
  if (sets.isEmpty || length < sets.length) throw ArgumentError('length $length, sets $sets');
  final all = sets.map((s) => s.of(lookAlikes: lookAlikes)).join();
  // Bốc lại từ đầu tới khi đủ nhóm, để mọi mật khẩu hợp lệ có xác suất như nhau.
  while (true) {
    final p = String.fromCharCodes([for (var i = 0; i < length; i++) all.codeUnitAt(_random.nextInt(all.length))]);
    if (sets.every((s) => p.split('').any(s.all.contains))) return p;
  }
}

/// Số bit ngẫu nhiên, để đánh giá độ mạnh.
double passwordBits(int length, Set<CharSet> sets, {bool lookAlikes = false}) =>
    length * log(sets.fold(0, (n, s) => n + s.of(lookAlikes: lookAlikes).length)) / ln2;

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

/// Mã PIN ngẫu nhiên. Bốc lại khi ra dãy mà kẻ gian thử đầu tiên: một số lặp lại, dãy tăng giảm, năm sinh, ngày tháng.
String generatePin(int length) {
  if (length < 4) throw ArgumentError('length $length');
  while (true) {
    final pin = [for (var i = 0; i < length; i++) _random.nextInt(10)].join();
    if (!isEasyPin(pin)) return pin;
  }
}

/// PIN nằm trong nhóm hay bị đoán trúng.
bool isEasyPin(String pin) {
  final d = pin.codeUnits;
  if (d.toSet().length < 3) return true;
  final steps = {for (var i = 1; i < d.length; i++) (d[i] - d[i - 1] + 10) % 10};
  if (steps.length == 1) return true;
  // Hai nửa giống nhau: 1212, 123123.
  if (pin.length.isEven && pin.substring(0, pin.length ~/ 2) == pin.substring(pin.length ~/ 2)) return true;
  bool within(String s, int low, int high) => int.parse(s) >= low && int.parse(s) <= high;
  if (pin.length == 4) return within(pin, 1930, 2039) || (within(pin.substring(0, 2), 1, 31) && within(pin.substring(2), 1, 12));
  if (pin.length == 6) return within(pin.substring(0, 2), 1, 31) && within(pin.substring(2, 4), 1, 12);
  return pin.length == 8 && within(pin.substring(0, 2), 1, 31) && within(pin.substring(2, 4), 1, 12) && within(pin.substring(4), 1930, 2039);
}

/// Tên đăng nhập đọc được, không gợi ra người dùng là ai. [digits] là số chữ số ở cuối.
String generateUsername({int syllables = 3, int digits = 2}) =>
    [for (var i = 0; i < syllables; i++) _syllables[_random.nextInt(_syllables.length)]].join() +
    [for (var i = 0; i < digits; i++) CharSet.digits.chars[_random.nextInt(CharSet.digits.chars.length)]].join();
