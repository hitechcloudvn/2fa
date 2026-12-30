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

/// Dò xem khoá này phải đặt thế nào mới ra đúng [code] mà ứng dụng khác đang hiện: số chữ số, chu kỳ, thuật toán,
/// loại mã. Trả về [account] đã chỉnh, giống thiết lập đang có nhất đứng trước. Rỗng là không cách nào khớp,
/// tức khoá sai hoặc đồng hồ lệch quá xa.
List<Account> findSettings(Account account, String code, DateTime now) {
  final wanted = code.replaceAll(RegExp(r'[\s\-]'), '').toUpperCase(), found = <Account>[];
  if (wanted.length < 5 || wanted.length > 10) return found;
  void tryOut(Account a) {
    if (found.any(a.sameSecretAs)) return;
    // Mã vừa đổi, hoặc hai máy lệch vài giây.
    for (final shift in [0, -1, 1]) {
      if (generateCode(a, now.add(Duration(seconds: a.period * shift))).toUpperCase() == wanted) return found.add(a);
    }
  }

  if (account.type == OtpType.motp || account.type == OtpType.yandex) {
    tryOut(account);
    return found;
  }
  if (account.type == OtpType.totp) tryOut(account);
  if (wanted.length == 5) tryOut(account.copyWith(type: OtpType.steam, period: 30));
  if (!RegExp(r'^\d+$').hasMatch(wanted)) return found;
  for (final algorithm in {account.algorithm, ...OtpAlgorithm.values}) {
    for (final period in {account.period, 30, 60, 15, 20, 10, 45, 90, 120}) {
      tryOut(account.copyWith(type: OtpType.totp, algorithm: algorithm, digits: wanted.length, period: period));
    }
  }
  // Theo bộ đếm: khớp ở lượt nào thì mã kế tiếp là lượt sau đó.
  for (final algorithm in {account.algorithm, ...OtpAlgorithm.values}) {
    for (var i = account.counter; i <= account.counter + 50; i++) {
      final a = account.copyWith(type: OtpType.hotp, algorithm: algorithm, digits: wanted.length, counter: i);
      if (generateCode(a, now) == wanted) {
        found.add(a.copyWith(counter: i + 1));
        break;
      }
    }
  }
  return found;
}
