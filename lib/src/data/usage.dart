import 'vault.dart';

const usageKey = 'usageDays', _keep = 90;

/// Khoá theo ngày: 20260131.
String _day(DateTime t) => '${t.year * 10000 + t.month * 100 + t.day}';

/// Cộng một lượt chép mã vào ngày [now], bỏ các ngày đã quá lâu. Chỉ có số lượt, không có tên tài khoản.
Map<String, Object?> countUsage(Object? old, DateTime now) {
  final oldest = _day(DateTime(now.year, now.month, now.day - _keep));
  final days = {
    for (final MapEntry(:key, :value) in (old is Map ? old : const {}).entries)
      if (key is String && value is int && key.compareTo(oldest) >= 0) key: value,
  };
  return {...days, _day(now): (days[_day(now)] ?? 0) + 1};
}

/// Số lần chép mã theo ngày, chỉ ở máy này: nằm trong kho mã hoá, không đồng bộ và không vào bản sao lưu.
extension Usage on Vault {
  /// [count] ngày gần nhất, cũ trước, ngày không dùng là 0.
  List<(DateTime, int)> usageDays(int count, {DateTime? now}) {
    final today = now ?? DateTime.now(), m = localValue(usageKey);
    return [
      for (var i = count - 1; i >= 0; i--)
        if (DateTime(today.year, today.month, today.day - i) case final d) (d, m is Map && m[_day(d)] is int ? m[_day(d)] as int : 0),
    ];
  }
}
