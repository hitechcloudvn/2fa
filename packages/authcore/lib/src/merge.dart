import 'dart:convert';
import 'dart:math';

import 'account.dart';
import 'otp.dart';

const trashRetention = Duration(days: 30);

/// Gộp hai danh sách: với mỗi tài khoản, bản sửa sau thắng. Kết quả không phụ thuộc thứ tự
/// hai bên, nên mọi máy đều hội tụ về cùng một trạng thái.
List<Account> mergeAccounts(List<Account> a, List<Account> b) {
  final result = {for (final x in a) x.id: x};
  for (final y in b) {
    final x = result[y.id];
    result[y.id] = x == null ? y : _pick(x, y);
  }
  return result.values.toList();
}

Account _pick(Account x, Account y) {
  Account win;
  if (x.updatedAt != y.updatedAt) {
    win = x.updatedAt > y.updatedAt ? x : y;
  } else if (x.purged != y.purged) {
    win = x.purged ? x : y;
  } else {
    win = jsonEncode(x.toJson()).compareTo(jsonEncode(y.toJson())) >= 0 ? x : y;
  }
  if (win.purged) return win;
  return win.copyWith(
    // Lùi bộ đếm HOTP sẽ làm mã bị máy chủ từ chối, nên luôn lấy số lớn hơn.
    counter: win.type == OtpType.hotp ? max(x.counter, y.counter) : null,
    usageCount: max(x.usageCount, y.usageCount),
    lastUsed: max(x.lastUsed, y.lastUsed),
  );
}

/// Xoá hẳn những tài khoản đã nằm trong thùng rác quá [trashRetention].
/// Giữ nguyên mốc sửa để lần khôi phục ở máy khác, vốn có mốc mới hơn, vẫn thắng.
List<Account> purgeExpired(List<Account> accounts, DateTime now) {
  final limit = now.subtract(trashRetention).millisecondsSinceEpoch;
  return [
    for (final a in accounts) a.inTrash && a.deletedAt! < limit ? a.tombstone() : a,
  ];
}

/// So sánh nội dung đồng bộ, bỏ qua thống kê sử dụng và thứ tự trong danh sách.
bool sameAccounts(List<Account> a, List<Account> b) {
  if (a.length != b.length) return false;
  final m = {for (final x in a) x.id: jsonEncode(x.toJson())};
  return b.every((y) => m[y.id] == jsonEncode(y.toJson()));
}
