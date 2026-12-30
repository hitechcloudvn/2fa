import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:authcore/authcore.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../platform/device.dart';
import 'usage.dart';

enum VaultStatus {
  loading,

  /// Chưa có kho: hiện màn hình chào.
  setup,
  locked,
  unlocked,

  /// Có tệp kho nhưng không còn khoá, thường do cài lại ứng dụng. Cần khôi phục từ bản sao lưu.
  lost,

  /// Không đọc được tệp kho hoặc kho khoá của máy, xem [Vault.error].
  failed,
}

/// Giữ danh sách tài khoản trong bộ nhớ và ghi xuống tệp đã mã hoá sau mỗi thay đổi.
class Vault extends ChangeNotifier {
  Vault(this.device, this.dir);

  final Device device;
  final Directory dir;

  VaultStatus status = VaultStatus.loading;

  /// Lý do của [VaultStatus.failed].
  Object? error;
  List<Account> _all = const [];
  Map<String, Object?> _local = {};

  Uint8List? _key;
  VaultFile? _file;
  (Kdf, Uint8List)? _password;
  bool _deviceAuth = false;
  Future<void> _writing = Future.value();

  /// Xong khi mọi thay đổi tới lúc này đã nằm trên đĩa.
  Future<void> get saved => _writing;
  int _pauses = 0;
  Duration _pauseLimit = Duration.zero;

  /// Tăng mỗi khi nội dung cần đồng bộ thay đổi do người dùng.
  int revision = 0;

  File get _path => File(p.join(dir.path, 'vault.json'));

  /// Mọi mục, kể cả thùng rác và dấu vết đã xoá.
  List<Account> get everything => _all;
  List<Account> get accounts => [for (final a in _all) if (a.isActive) a];
  List<Account> get trash => [for (final a in _all) if (a.inTrash) a]
    ..sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));
  List<String> get tags =>
      {for (final a in accounts) ...a.tags}.toList()..sort((a, b) => foldText(a).compareTo(foldText(b)));

  bool get hasPassword => _password != null || (_file?.hasPassword ?? false);

  /// Mở bằng vân tay, khuôn mặt hoặc khoá màn hình.
  bool get deviceAuth => _deviceAuth;
  bool get hasLock => hasPassword || _deviceAuth;

  /// Đang mở hộp thoại của hệ điều hành thì được rời ứng dụng lâu tới chừng này mà chưa khoá.
  Duration get pauseLimit => _pauses > 0 ? _pauseLimit : Duration.zero;

  Future<void> init() async {
    error = null;
    try {
      await dir.create(recursive: true);
      if (!await _path.exists()) {
        _set(VaultStatus.setup);
        return;
      }
      final file = _file = VaultFile.parse(await _path.readAsBytes());
      _deviceAuth = file.deviceAuth;
      if (file.hasPassword || file.deviceAuth) {
        // Chưa mở khoá thì không đọc khoá ra, và tệp đã có mật khẩu thì không bao giờ tự mở. Khoá sót
        // lại trong máy vì lần gỡ trước không thành thì gỡ tiếp.
        _set(VaultStatus.locked);
        if (!file.deviceAuth) await _forgetDeviceKey();
        return;
      }
      final key = await device.readKey();
      key == null ? _set(VaultStatus.lost) : await _open(key);
    } on Object catch (e) {
      error = e;
      _set(VaultStatus.failed);
    }
  }

  void _set(VaultStatus s) {
    status = s;
    notifyListeners();
  }

  /// Tạo kho mới. Nếu máy không có kho khoá dùng được thì bắt buộc phải có [password].
  Future<void> create({String? password}) async {
    final key = VaultFile.newKey(), slot = password == null ? null : await VaultFile.wrapKey(key, password);
    if (password == null) await _storeKey(key);
    // Không xoá kho cũ đã mất khoá, chỉ dời sang bên. Chỉ dời khi khoá mới đã có chỗ cất: máy không cất được khoá mà
    // người dùng lại thôi không đặt mật khẩu thì kho cũ phải còn nguyên để thử lại.
    if (await _path.exists()) await _path.rename('${_path.path}.lost-${DateTime.now().millisecondsSinceEpoch}');
    if (password != null) await _forgetDeviceKey();
    _password = slot;
    _deviceAuth = false;
    _key = key;
    _all = const [];
    _local = {};
    status = VaultStatus.unlocked;
    await _save();
    notifyListeners();
  }

  /// Đọc lại để chắc chắn khoá đã nằm trong máy trước khi dựa vào nó.
  Future<void> _storeKey(Uint8List key) async {
    await device.writeKey(key);
    if (!listEquals(await device.readKey(), key)) throw StateError('keystore');
  }

  Future<void> _forgetDeviceKey() async {
    try {
      await device.deleteKey(known: _key);
    } on Exception catch (e) {
      debugPrint('Không xoá được khoá trong máy: $e');
    }
  }

  Future<void> _open(Uint8List key) async {
    // Vừa khoá xong mà còn thay đổi đang ghi: đọc sớm là lấy phải bản cũ, rồi lần ghi sau đè mất bản mới.
    await _writing;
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
    // Lần gỡ trước có thể không thành, hoặc lúc khởi động chưa dám chắc khoá nằm ở đó là của mình.
    if (file.hasPassword && !file.deviceAuth) await _forgetDeviceKey();
  }

  /// Ném [WrongPasswordException] nếu sai.
  Future<void> unlockWithPassword(String password) async =>
      _open(await _file!.unlockWithPassword(password));

  Future<bool> unlockWithDevice(String reason) async {
    if (!_deviceAuth || !await withoutAutoLock(() => device.authenticate(reason))) return false;
    final key = await device.readKey();
    if (key != null) {
      await _open(key);
      return true;
    }
    if (hasPassword) {
      throw FormatException(tr('Khoá lưu trong máy không còn. Hãy mở bằng mật khẩu.', 'The key stored on this device is gone. Please use your password.'));
    }
    _set(VaultStatus.lost);
    return false;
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

  /// Nới thời gian tự khoá trong lúc mở hộp thoại của hệ điều hành (chọn tệp, đăng nhập...). Có trần
  /// [limit], vì người dùng có thể bỏ máy đi giữa chừng.
  Future<T> withoutAutoLock<T>(Future<T> Function() action, {Duration limit = const Duration(minutes: 2)}) async {
    _pauses++;
    if (_pauses == 1 || limit > _pauseLimit) _pauseLimit = limit;
    try {
      return await action();
    } finally {
      // Sự kiện quay lại ứng dụng có thể tới trễ hơn kết quả một chút.
      Timer(const Duration(seconds: 1), () => _pauses--);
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
    if (slot == null || deviceAuth) await _storeKey(key);
    final (oldSlot, oldAuth) = (_password, _deviceAuth);
    _password = slot;
    _deviceAuth = deviceAuth;
    try {
      await _save();
    } on Object {
      _password = oldSlot;
      _deviceAuth = oldAuth;
      rethrow;
    }
    // Chỉ gỡ khoá khỏi máy sau khi tệp kho có mật khẩu đã nằm trên đĩa.
    if (slot != null && !deviceAuth) await _forgetDeviceKey();
    notifyListeners();
  }

  Future<void> _save() {
    final key = _key;
    if (key == null) throw StateError('Kho đang khoá');
    final data = VaultData(accounts: _all, local: {..._local});
    final password = _password, deviceAuth = _deviceAuth;
    final next = _writing.then((_) async {
      final bytes = await VaultFile.encode(key, data, password, deviceAuth: deviceAuth);
      final tmp = File('${_path.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(_path.path);
      unawaited(device.excludeFromBackup(_path).catchError((Object e) => debugPrint('excludeFromBackup: $e')));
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

  Future<void> update(Account a) => updateAll([a]);

  Future<void> updateAll(List<Account> items) {
    final m = {for (final a in items) a.id: a};
    // Mốc mới phải lớn hơn cả mốc đang có trong kho, không thì lần gộp sau bản cũ lại thắng.
    return _change([for (final x in _all) if (m[x.id] case final y?) y.copyWith(updatedAt: max(x.updatedAt, y.updatedAt)).edited() else x]);
  }

  /// Sửa bản đang nằm trong kho của [items]. Bản mà trang hay bảng chọn đang giữ có thể đã cũ: ghi thẳng nó xuống là đè
  /// mất tên, mã dự phòng hay bộ đếm vừa đồng bộ về.

  Future<void> edit(Iterable<Account> items, Account Function(Account) change) {
    final ids = {for (final a in items) a.id};
    return updateAll([for (final x in _all) if (ids.contains(x.id) && !x.purged) change(x)]);
  }

  Future<void> moveToTrash(List<Account> items) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return edit(items, (a) => a.copyWith(deletedAt: () => a.deletedAt ?? now));
  }

  Future<void> restoreFromTrash(List<Account> items) => edit(items, (a) => a.copyWith(deletedAt: () => null));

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

  Future<void> markUsed(Account a) {
    _local[usageKey] = countUsage(_local[usageKey], DateTime.now());
    return _change([
      for (final x in _all)
        x.id == a.id
            ? x.copyWith(usageCount: x.usageCount + 1, lastUsed: DateTime.now().millisecondsSinceEpoch)
            : x,
    ], content: false);
  }

  /// Bản đang nằm trong kho của [id], null nếu không còn.
  Account? find(String id) => _all.where((a) => a.id == id && !a.purged).firstOrNull;

  /// Đổi khoá hoặc thiết lập mã của một tài khoản. Bản trước đó vào thùng rác, để còn lấy lại được nếu khoá mới sai.
  Future<void> replaceKey(Account before, Account after) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _change([..._all, before.copyWith(id: newId(), pinned: false, updatedAt: now, deletedAt: () => now)]);
    await update(after);
  }

  /// Nhận kết quả đồng bộ. Gộp lần nữa vì người dùng có thể vừa sửa trong lúc đang tải. [content] là dữ liệu tới từ
  /// đường khác, như ghép máy, nên còn phải sao lưu và đẩy lên nơi đồng bộ.
  Future<void> applySync(List<Account> merged, {bool content = false}) async {
    if (status != VaultStatus.unlocked) return;
    final next = mergeAccounts(_all, merged);
    if (!sameAccounts(next, _all)) await _change(next, content: content);
  }

  bool isDuplicate(Account a) => _all.any((x) => x.isActive && x.sameSecretAs(a));

  /// Xoá toàn bộ dữ liệu trên máy này.
  Future<void> wipe() async {
    await _writing;
    await _forgetDeviceKey();
    if (await _path.exists()) await _path.delete();
    final hub = Directory(p.join(dir.path, 'hub'));
    if (await hub.exists()) await hub.delete(recursive: true);
    _key = null;
    _file = null;
    _password = null;
    _deviceAuth = false;
    _all = const [];
    _local = {};
    _set(VaultStatus.setup);
  }
}
