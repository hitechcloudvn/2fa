import 'dart:convert';

import 'account.dart';
import 'otp.dart';

/// Kết quả soát các tài khoản, dùng cho trang Kiểm tra bảo mật.
class AccountHealth {
  AccountHealth(this.weak, this.duplicates, this.withoutRecovery);

  /// Khoá ngắn hơn 80 bit, tức dưới mức tối thiểu các dịch vụ lớn đang dùng.
  final List<Account> weak;

  /// Các nhóm tài khoản sinh ra cùng một mã.
  final List<List<Account>> duplicates;

  /// Chưa lưu mã dự phòng, hoặc đã dùng hết.
  final List<Account> withoutRecovery;

  factory AccountHealth.of(List<Account> accounts) {
    final groups = <String, List<Account>>{};
    for (final a in accounts) {
      final key = [a.type.name, a.algorithm.name, a.digits, a.period, a.pin, base64.encode(a.secret)].join('|');
      (groups[key] ??= []).add(a);
    }
    return AccountHealth(
      // mOTP dùng khoá 64 bit theo chuẩn riêng, không tính là lỗi của người dùng.
      [for (final a in accounts) if (a.type != OtpType.motp && a.secret.length < 10) a],
      [for (final g in groups.values) if (g.length > 1) g],
      [for (final a in accounts) if (a.recovery.every((r) => r.used)) a],
    );
  }
}

const _plain = {
  'àáảãạăằắẳẵặâầấẩẫậ': 'a', 'èéẻẽẹêềếểễệ': 'e', 'ìíỉĩị': 'i', 'òóỏõọôồốổỗộơờớởỡợ': 'o', 'ùúủũụưừứửữự': 'u', 'ỳýỷỹỵ': 'y', 'đ': 'd',
};
final _fold = {for (final e in _plain.entries) for (final c in e.key.split('')) c: e.value};

/// Chữ thường không dấu, để gõ "ca nhan" vẫn tìm thấy "Cá nhân".
String foldText(String s) => s.toLowerCase().split('').map((c) => _fold[c] ?? c).join();
