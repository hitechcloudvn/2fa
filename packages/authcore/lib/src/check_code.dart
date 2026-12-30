import 'account.dart';
import 'otp.dart';

/// Một tài khoản sinh ra đúng mã đang đối chiếu.
class CodeMatch {
  const CodeMatch(this.account, this.shift);
  final Account account;

  /// Mã thuộc về lúc nào so với bây giờ: âm là đã qua, dương là chưa tới. HOTP không theo giờ nên luôn là 0.
  final Duration shift;

  /// Lệch tối đa một chu kỳ: chỉ là mã vừa đổi, đồng hồ không sai.
  bool get onTime => shift.abs() <= Duration(seconds: account.period);
}

/// Tìm xem [code] là mã của tài khoản nào, trong khoảng [reach] trước và sau [now].
List<CodeMatch> findCode(List<Account> accounts, String code, DateTime now, {Duration reach = const Duration(minutes: 10)}) {
  final wanted = code.replaceAll(RegExp(r'[\s\-]'), '').toLowerCase(), found = <CodeMatch>[];
  for (final a in accounts) {
    if (a.digits != wanted.length) continue;
    if (a.type == OtpType.hotp) {
      if ([for (var i = 0; i <= 10; i++) i].any((i) => generateCode(a.copyWith(counter: a.counter + i), now) == wanted)) {
        found.add(CodeMatch(a, Duration.zero));
      }
      continue;
    }
    final period = Duration(seconds: a.period), steps = (reach.inSeconds / a.period).ceil();
    // Đi từ gần ra xa, gặp mã đúng đầu tiên là dừng.
    search:
    for (var i = 0; i <= steps; i++) {
      for (final step in {-i, i}) {
        if (generateCode(a, now.add(period * step)).toLowerCase() != wanted) continue;
        found.add(CodeMatch(a, period * step));
        break search;
      }
    }
  }
  return found..sort((a, b) => a.shift.abs().compareTo(b.shift.abs()));
}
