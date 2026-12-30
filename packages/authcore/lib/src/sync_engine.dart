import 'account.dart';
import 'envelope.dart';
import 'merge.dart';
import 'remote/remote_store.dart';

class SyncResult {
  SyncResult(this.accounts, this.key, {required this.pulled, required this.pushed});
  final List<Account> accounts;
  final DerivedKey key;

  /// Máy này có nhận thay đổi từ đám mây không, và có đẩy thay đổi lên không.
  final bool pulled, pushed;
}

/// Đồng bộ một lượt: đọc, giải mã, gộp, rồi ghi lại nếu có khác biệt. Nếu máy khác vừa ghi xen
/// vào thì đọc và gộp lại. Truyền [newPassword] để mã hoá lại bằng mật khẩu khác.
Future<SyncResult> syncOnce({
  required RemoteStore store,
  required List<Account> local,
  required String password,
  DerivedKey? cached,
  String? newPassword,
  int attempts = 4,
}) async {
  var key = cached;
  for (var i = 1;; i++) {
    final blob = await store.read();
    var remote = const <Account>[];
    if (blob != null) {
      (remote, key) = await BackupEnvelope.decrypt(blob.bytes, password, cached: key);
    }
    final merged = purgeExpired(mergeAccounts(local, remote), DateTime.now());
    final pulled = !sameAccounts(merged, local);
    if (newPassword == null && blob != null && sameAccounts(merged, remote)) {
      return SyncResult(merged, key!, pulled: pulled, pushed: false);
    }
    final target = newPassword ?? password;
    final writeKey = key != null && key.password == target ? key : await DerivedKey.create(target);
    try {
      await store.write(await BackupEnvelope.encrypt(merged, writeKey), previous: blob);
      return SyncResult(merged, writeKey, pulled: pulled, pushed: true);
    } on RemoteConflict {
      if (i >= attempts) rethrow;
      await Future<void>.delayed(Duration(milliseconds: 300 * i));
    }
  }
}
