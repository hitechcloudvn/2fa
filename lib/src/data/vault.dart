import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:authcore/authcore.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../platform/device.dart';

enum VaultStatus {
  loading,

  /// Chưa có kho: hiện màn hình chào.
  setup,
  locked,
  unlocked,

  /// Có tệp kho nhưng không còn khoá, thường do cài lại ứng dụng. Cần khôi phục từ bản sao lưu.
  lost,
}

/// Giữ danh sách tài khoản trong bộ nhớ và ghi xuống tệp đã mã hoá sau mỗi thay đổi.
class Vault extends ChangeNotifier {
  Vault(this.device, this.dir);

  final Device device;
  final Directory dir;

  VaultStatus status = VaultStatus.loading;
  List<Account> _all = const [];
  Map<String, Object?> _local = {};

  Uint8List? _key;
  VaultFile? _file;
  (Kdf, Uint8List)? _password;
  bool _deviceAuth = false, _keyInDevice = false;
  Future<void> _writing = Future.value();
  int _pauseAutoLock = 0;

  /// Tăng mỗi khi nội dung cần đồng bộ thay đổi do người dùng.
  int revision = 0;

  File get _path => File(p.join(dir.path, 'vault.json'));

  /// Mọi mục, kể cả thùng rác và dấu vết đã xoá.
  List<Account> get everything => _all;
  List<Account> get accounts => [for (final a in _all) if (a.isActive) a];
  List<Account> get trash => [for (final a in _all) if (a.inTrash) a]
    ..sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));
  List<String> get tags => {for (final a in accounts) ...a.tags}.toList()..sort();

  bool get hasPassword => _password != null || (_file?.hasPassword ?? false);

  /// Mở bằng vân tay, khuôn mặt hoặc khoá màn hình.
  bool get deviceAuth => _deviceAuth;
  bool get hasLock => hasPassword || _deviceAuth;
  bool get autoLockPaused => _pauseAutoLock > 0;

  Future<void> init() async {
    await dir.create(recursive: true);
    StoredKey? stored;
    if (await _path.exists()) {
      _file = VaultFile.parse(await _path.readAsBytes());
      try {
        stored = await device.readKey();
      } on Exception catch (e) {
        debugPrint('Không đọc được kho khoá của máy: $e');
        if (!_file!.hasPassword) rethrow;
      }
      _keyInDevice = stored != null;
      _deviceAuth = stored?.requireAuth ?? false;
      if (stored == null && !_file!.hasPassword) {
        status = VaultStatus.lost;
      } else if (stored != null && !stored.requireAuth) {
        await _open(stored.key);
        return;
      } else {
        status = VaultStatus.locked;
      }
    } else {
      status = VaultStatus.setup;
    }
    notifyListeners();
  }

  /// Tạo kho mới. Nếu máy không có kho khoá dùng được thì bắt buộc phải có [password].
  Future<void> create({String? password}) async {
    if (await _path.exists()) {
      // Không xoá kho cũ đã mất khoá, chỉ dời sang bên.
      await _path.rename('${_path.path}.lost-${DateTime.now().millisecondsSinceEpoch}');
    }
    final key = VaultFile.newKey();
    _password = password == null ? null : await VaultFile.wrapKey(key, password);
    if (password == null) {
      await device.writeKey(StoredKey(key, requireAuth: false));
      // Đọc lại để chắc chắn khoá đã nằm trong máy trước khi ghi dữ liệu.
      if (!listEquals((await device.readKey())?.key, key)) throw StateError('keystore');
      _keyInDevice = true;
    } else {
      await _forgetDeviceKey();
    }
    _deviceAuth = false;
    _key = key;
    _all = const [];
    _local = {};
    status = VaultStatus.unlocked;
    await _save();
    notifyListeners();
  }

  Future<void> _forgetDeviceKey() async {
    _keyInDevice = false;
    try {
      await device.deleteKey();
    } on Exception catch (e) {
      debugPrint('Không xoá được khoá trong máy: $e');
    }
  }

  Future<void> _open(Uint8List key) async {
    final file = VaultFile.parse(await _path.readAsBytes());
    final data = await file.open(key);
    _file = file;
    _password = file.hasPassword ? (file.kdf!, file.wrappedKey!) : null;
    _key = key;
    _local = {...data.local};
    final cleaned = purgeExpired(data.accounts, DateTime.now());
    final purged = !sameAccounts(cleaned, data.accounts);
    _all = cleaned;
    status = VaultStatus.unlocked;
    notifyListeners();
    if (purged) await _save();
  }

  /// Ném [WrongPasswordException] nếu sai.
  Future<void> unlockWithPassword(String password) async =>
      _open(await _file!.unlockWithPassword(password));

  Future<bool> unlockWithDevice(String reason) async {
    if (!_deviceAuth || !await withoutAutoLock(() => device.authenticate(reason))) return false;
    final stored = await device.readKey();
    if (stored == null) return false;
    await _open(stored.key);
    return true;
  }

  Future<void> lock() async {
    if (status != VaultStatus.unlocked || !hasLock) return;
    status = VaultStatus.locked;
    notifyListeners();
    await _writing;
    if (status != VaultStatus.locked) return;
    _key = null;
    _all = const [];
    _local = {};
  }

  /// Tạm ngừng tự khoá trong lúc mở hộp thoại của hệ điều hành (chọn tệp, đăng nhập...).
  Future<T> withoutAutoLock<T>(Future<T> Function() action) async {
    _pauseAutoLock++;
    try {
      return await action();
    } finally {
      // Sự kiện quay lại ứng dụng có thể tới trễ hơn kết quả một chút.
      Timer(const Duration(seconds: 1), () => _pauseAutoLock--);
    }
  }

  /// Kiểm tra lại người dùng trước thao tác nhạy cảm.
  Future<bool> checkPassword(String password) async {
    try {
      final f = VaultFile.parse(await _path.readAsBytes());
      return listEquals(await f.unlockWithPassword(password), _key);
    } on WrongPasswordException {
      return false;
    }
  }

  /// Đặt cách khoá ứng dụng. [password] rỗng nghĩa là giữ nguyên, null là bỏ mật khẩu.
  Future<void> setLock({required String? password, required bool deviceAuth}) async {
    final key = _key!;
    final slot = password == null
        ? null
        : password.isEmpty
            ? _password
            : await VaultFile.wrapKey(key, password);
    if (slot == null || deviceAuth) {
      await device.writeKey(StoredKey(key, requireAuth: deviceAuth));
      _keyInDevice = true;
    }
    _password = slot;
    _deviceAuth = deviceAuth;
    await _save();
    // Chỉ gỡ khoá khỏi máy sau khi tệp kho có mật khẩu đã nằm trên đĩa.
    if (slot != null && !deviceAuth && _keyInDevice) await _forgetDeviceKey();
    notifyListeners();
  }

  Future<void> _save() {
    final key = _key;
    if (key == null) throw StateError('Kho đang khoá');
    final data = VaultData(accounts: _all, local: {..._local});
    final password = _password;
    final next = _writing.then((_) async {
      final bytes = await VaultFile.encode(key, data, password);
      final tmp = File('${_path.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(_path.path);
      _file = VaultFile.parse(bytes);
    });
    _writing = next.catchError((Object _) {});
    return next;
  }

  Object? localValue(String key) => _local[key];

  Future<void> setLocal(String key, Object? value) async {
    value == null ? _local.remove(key) : _local[key] = value;
    await _save();
    notifyListeners();
  }

  Future<void> _change(List<Account> all, {bool content = true}) {
    _all = all;
    if (content) revision++;
    notifyListeners();
    return _save();
  }

  Future<void> add(List<Account> items) {
    var order = _all.fold(-1, (m, a) => a.order > m ? a.order : m);
    // Mã mới: tệp nhập có thể mang mã trùng với mục đã xoá.
    return _change([..._all, for (final a in items) a.copyWith(id: newId(), order: ++order, purged: false, deletedAt: () => null).edited()]);
  }

  /// Khôi phục từ bản sao lưu của chính ứng dụng: giữ nguyên mã định danh và gộp với dữ liệu hiện
  /// có. Mục đã xoá thì sống lại, mục đang dùng chỉ đổi khi bản sao lưu mới hơn.
  Future<void> restore(List<Account> items) {
    final now = {for (final a in _all) a.id: a};
    return _change(mergeAccounts(_all, [
      for (final a in items)
        now[a.id]?.isActive ?? true
            ? a
            : a.copyWith(updatedAt: max(a.updatedAt, now[a.id]!.updatedAt)).edited(),
    ]));
  }

  Future<void> update(Account a) =>
      _change([for (final x in _all) x.id == a.id ? a.edited() : x]);

  Future<void> moveToTrash(Account a) =>
      update(a.copyWith(deletedAt: () => DateTime.now().millisecondsSinceEpoch));

  Future<void> restoreFromTrash(Account a) => update(a.copyWith(deletedAt: () => null));

  Future<void> deleteForever(List<Account> items) {
    final ids = {for (final a in items) a.id};
    return _change([for (final x in _all) ids.contains(x.id) ? x.edited().tombstone() : x]);
  }

  Future<void> reorder(List<Account> ordered) {
    final index = {for (var i = 0; i < ordered.length; i++) ordered[i].id: i};
    return _change([
      for (final x in _all)
        index[x.id] == null || index[x.id] == x.order ? x : x.copyWith(order: index[x.id]).edited(),
    ]);
  }

  Future<void> markUsed(Account a) => _change([
        for (final x in _all)
          x.id == a.id
              ? x.copyWith(usageCount: x.usageCount + 1, lastUsed: DateTime.now().millisecondsSinceEpoch)
              : x,
      ], content: false);

  /// Nhận kết quả đồng bộ. Gộp lần nữa vì người dùng có thể vừa sửa trong lúc đang tải.
  Future<void> applySync(List<Account> merged) async {
    if (status != VaultStatus.unlocked) return;
    final next = mergeAccounts(_all, merged);
    if (!sameAccounts(next, _all)) await _change(next, content: false);
  }

  bool isDuplicate(Account a) => accounts.any((x) => x.sameSecretAs(a));

  /// Xoá toàn bộ dữ liệu trên máy này.
  Future<void> wipe() async {
    await _writing;
    await _forgetDeviceKey();
    if (await _path.exists()) await _path.delete();
    _key = null;
    _file = null;
    _password = null;
    _deviceAuth = false;
    _all = const [];
    _local = {};
    status = VaultStatus.setup;
    notifyListeners();
  }
}
