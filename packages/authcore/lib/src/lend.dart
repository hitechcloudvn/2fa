import 'account.dart';
import 'otp.dart';

/// Các mã của [a] trong khoảng [from] tới hết [span], để đưa cho người khác dùng tạm mà không lộ khoá.
/// Hết khoảng này họ không tính thêm được mã nào.
List<(DateTime start, DateTime end, String code)> lentCodes(Account a, DateTime from, Duration span) {
  if (!a.isTimeBased) throw ArgumentError.value(a.type, 'type');
  final p = a.period * 1000, end = from.add(span).millisecondsSinceEpoch;
  return [
    for (var t = from.millisecondsSinceEpoch ~/ p * p; t < end; t += p)
      if (DateTime.fromMillisecondsSinceEpoch(t) case final start)
        (start, start.add(Duration(milliseconds: p)), generateCode(a, start)),
  ];
}
