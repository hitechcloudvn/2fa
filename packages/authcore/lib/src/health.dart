import 'dart:convert';

import 'account.dart';
import 'otp.dart';

/// Kết quả soát các tài khoản, dùng cho trang Kiểm tra bảo mật.
class AccountHealth {
  AccountHealth(this.weak, this.duplicates, this.withoutRecovery, this.lowRecovery, this.unused);

  /// Khoá ngắn hơn 80 bit, tức dưới mức tối thiểu các dịch vụ lớn đang dùng.
  final List<Account> weak;

  /// Các nhóm tài khoản sinh ra cùng một mã.
  final List<List<Account>> duplicates;

  /// Chưa lưu mã dự phòng, hoặc đã dùng hết.
  final List<Account> withoutRecovery;

  /// Mã dự phòng sắp hết: còn một hoặc hai mã, trong khi đã dùng ít nhất một mã.
  final List<Account> lowRecovery;

  /// Lâu không chép mã ở máy này. Lượt dùng không đồng bộ, nên chỉ tính tài khoản từng được dùng ở đây.
  final List<Account> unused;

  factory AccountHealth.of(List<Account> accounts, {DateTime? now}) {
    final yearAgo = (now ?? DateTime.now()).subtract(const Duration(days: 365)).millisecondsSinceEpoch;
    int left(Account a) => a.recovery.where((r) => !r.used).length;
    final groups = <String, List<Account>>{};
    for (final a in accounts) {
      final key = [a.type.name, a.algorithm.name, a.digits, a.period, a.pin, base64.encode(a.secret)].join('|');
      (groups[key] ??= []).add(a);
    }
    return AccountHealth(
      // mOTP dùng khoá 64 bit theo chuẩn riêng, không tính là lỗi của người dùng.
      [for (final a in accounts) if (a.type != OtpType.motp && a.secret.length < 10) a],
      [for (final g in groups.values) if (g.length > 1) g],
      [for (final a in accounts) if (left(a) == 0) a],
      [for (final a in accounts) if (left(a) > 0 && left(a) <= 2 && left(a) < a.recovery.length) a],
      [for (final a in accounts) if (a.lastUsed > 0 && a.lastUsed < yearAgo) a]..sort((a, b) => a.lastUsed.compareTo(b.lastUsed)),
    );
  }
}

/// Gộp một nhóm trùng khoá: giữ mục có tên đầy đủ nhất, dồn nhãn, ghi chú và mã dự phòng của các mục kia
/// sang. Trả về mục giữ lại và các mục thừa.
(Account keep, List<Account> extra) mergeTwins(List<Account> twins) {
  int score(Account a) => (a.issuer.isEmpty ? 0 : 4) + (a.name.isEmpty ? 0 : 2) + (a.pinned ? 1 : 0);
  // Bằng điểm thì giữ mục đứng trước, để thứ tự trong danh sách không đổi.
  final keep = twins.reduce((a, b) => score(b) > score(a) || (score(b) == score(a) && b.order < a.order) ? b : a);
  final all = [keep, for (final a in twins) if (a.id != keep.id) a], codes = <String, bool>{};
  for (final r in all.expand((a) => a.recovery)) {
    codes[r.code] = (codes[r.code] ?? false) || r.used;
  }
  return (
    keep.copyWith(
      tags: {for (final a in all) ...a.tags}.toList(),
      note: {for (final a in all) if (a.note.trim().isNotEmpty) a.note.trim()}.join('\n'),
      recovery: [for (final e in codes.entries) RecoveryCode(e.key, used: e.value)],
      pinned: all.any((a) => a.pinned),
      // Có một mục đang ẩn thì vẫn ẩn: thà phải bỏ ẩn còn hơn lộ thứ người dùng đã giấu.
      hidden: all.any((a) => a.hidden),
    ),
    all.sublist(1),
  );
}

const _plain = {
  'àáảãạăằắẳẵặâầấẩẫậäåāą': 'a', 'èéẻẽẹêềếểễệëēėęě': 'e', 'ìíỉĩịîïīįı': 'i', 'òóỏõọôồốổỗộơờớởỡợöøōő': 'o', 'ùúủũụưừứửữựûüūůű': 'u',
  'ỳýỷỹỵÿ': 'y', 'đď': 'd', 'çćč': 'c', 'ğ': 'g', 'łľĺ': 'l', 'ñńň': 'n', 'řŕ': 'r', 'şșśš': 's', 'ţțť': 't', 'žźż': 'z', 'ß': 'ss', 'æ': 'ae', 'œ': 'oe',
};
final _fold = {for (final e in _plain.entries) for (final c in e.key.codeUnits) c: e.value};

/// Chữ thường không dấu, để gõ "ca nhan" vẫn tìm thấy "Cá nhân".
///
/// Chữ chép từ máy Apple hay để dấu rời khỏi chữ cái (U+0300 tới U+036F), bỏ luôn các dấu rời đó.
String foldText(String s) {
  final out = StringBuffer();
  for (final c in s.toLowerCase().codeUnits) {
    if (c < 0x80) {
      out.writeCharCode(c);
    } else if (c < 0x300 || c > 0x36F) {
      final plain = _fold[c];
      plain == null ? out.writeCharCode(c) : out.write(plain);
    }
  }
  return '$out';
}
