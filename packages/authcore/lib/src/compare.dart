import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'account.dart';

/// So một tài khoản trong bản sao lưu với kho đang dùng.
enum BackupDiff {
  /// Kho không có, hoặc đã xoá hẳn.
  missing,

  /// Đang nằm trong thùng rác.
  trashed,

  /// Có ở cả hai, bản trong tệp sửa sau.
  newer,

  /// Có ở cả hai, bản trong kho sửa sau.
  older,

  /// Khác mã định danh nhưng sinh ra cùng một mã, thường do nhập lại từ ứng dụng khác.
  twin,
  same,
}

class BackupEntry {
  BackupEntry(this.backup, this.now, this.diff, this.changes);
  final Account backup;

  /// Bản tương ứng trong kho, null khi [diff] là [BackupDiff.missing].
  final Account? now;
  final BackupDiff diff;

  /// Tên các ô khác nhau, theo khoá của [Account.toJson].
  final Set<String> changes;

  /// Nên khôi phục: thứ kho không có, hoặc bản trong tệp mới hơn.
  bool get suggested => diff == BackupDiff.missing || diff == BackupDiff.trashed || diff == BackupDiff.newer;

  /// Bản để đưa vào kho khi người dùng đã chọn mục này, kể cả khi kho đang có bản sửa sau.
  Account get chosen => backup.copyWith(updatedAt: max(backup.updatedAt, now?.id == backup.id ? now!.updatedAt : 0)).edited();
}

/// Thứ tự trong danh sách và bộ đếm HOTP không tính là khác: chép ngược bộ đếm sẽ làm mã bị từ chối.
const _ignored = {'updatedAt', 'order', 'counter', 'deletedAt'};

/// [vault] gồm cả thùng rác và dấu vết đã xoá. Mục đã xoá trong tệp bị bỏ qua: khôi phục không bao giờ được xoá gì.
List<BackupEntry> compareBackup(List<Account> vault, List<Account> backup) {
  final byId = {for (final a in vault) a.id: a};
  return [
    for (final b in backup)
      if (b.isActive)
        () {
          final now = byId[b.id];
          if (now == null || now.purged) {
            final twin = vault.where((a) => a.isActive && a.sameSecretAs(b)).firstOrNull;
            return BackupEntry(b, twin, twin == null ? BackupDiff.missing : BackupDiff.twin, const {});
          }
          if (now.inTrash) return BackupEntry(b, now, BackupDiff.trashed, const {});
          final x = b.toJson(), y = now.toJson();
          final changes = {for (final k in {...x.keys, ...y.keys}) if (!_ignored.contains(k) && jsonEncode(x[k]) != jsonEncode(y[k])) k};
          return BackupEntry(b, now, changes.isEmpty ? BackupDiff.same : (b.updatedAt > now.updatedAt ? BackupDiff.newer : BackupDiff.older), changes);
        }(),
  ];
}

/// Đổi khi nội dung đáng sao lưu đổi. Số lần dùng và lần dùng cuối không tính, nếu không chép mã một cái là lại ghi tệp.
String contentFingerprint(List<Account> accounts) => sha256
    .convert(utf8.encode(jsonEncode([for (final a in accounts) a.toJson()..remove('usageCount')..remove('lastUsed')])))
    .toString();
