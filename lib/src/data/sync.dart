import 'dart:async';
import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'backup.dart';
import 'oauth_apps.dart';
import 'vault.dart';

/// Thư mục trên máy tính, dùng với ứng dụng đồng bộ có sẵn: iCloud Drive, Google Drive,
/// OneDrive, Syncthing, ổ mạng...
class FolderStore implements RemoteStore {
  FolderStore(String folder) : _file = File(p.join(folder, remoteFileName));
  final File _file;

  String _revision(Uint8List b) => '${b.length}-${Object.hashAll(b)}';

  @override
  Future<RemoteBlob?> read() async {
    if (!await _file.parent.exists()) {
      throw RemoteException(tr('Không thấy thư mục ${_file.parent.path}', 'Folder not found: ${_file.parent.path}'));
    }
    if (!await _file.exists()) return null;
    final b = await _file.readAsBytes();
    return RemoteBlob(b, revision: _revision(b));
  }

  @override
  Future<void> write(Uint8List bytes, {RemoteBlob? previous}) async {
    if ((await read())?.revision != previous?.revision) throw RemoteConflict();
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(_file.path);
  }
}

enum SyncState { idle, running, failed }

/// Đồng bộ kho với nơi lưu người dùng đã chọn. Cấu hình nằm trong phần mã hoá của kho.
class SyncService extends ChangeNotifier {
  SyncService(this.vault) {
    vault.addListener(_onVault);
  }

  static const _configKey = 'sync';
  final Vault vault;

  SyncState state = SyncState.idle;
  Object? error;
  DateTime? lastSync;
  DerivedKey? _key;
  Timer? _timer;
  int _seen = 0;
  bool _wasUnlocked = false, _again = false;

  Map<String, Object?>? get config => (vault.localValue(_configKey) as Map?)?.cast();
  String? get provider => config?['provider'] as String?;
  bool get enabled => config != null;

  void _onVault() {
    final unlocked = vault.status == VaultStatus.unlocked;
    if (unlocked && !_wasUnlocked) {
      _seen = vault.revision;
      _schedule(Duration.zero);
    } else if (unlocked && vault.revision != _seen) {
      _seen = vault.revision;
      _schedule(const Duration(seconds: 4));
    } else if (!unlocked) {
      _timer?.cancel();
      _key = null;
    }
    _wasUnlocked = unlocked;
  }

  void _schedule(Duration delay) {
    if (!enabled) return;
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(run()));
  }

  RemoteStore _open(Map<String, Object?> c) {
    String s(String k) => c[k] as String? ?? '';
    final provider = s('provider');
    OAuthSession session() => OAuthSession(
          oauthConfig(provider) ??
              (throw RemoteException(tr('Bản dựng này chưa hỗ trợ $provider', '$provider is not available in this build'))),
          OAuthToken.fromJson((c['token'] as Map).cast()),
          onRefresh: (t) async {
            c['token'] = t.toJson();
            if (enabled && vault.status == VaultStatus.unlocked) await vault.setLocal(_configKey, c);
          },
        );
    return switch (provider) {
      'google' => GoogleDriveStore(session()),
      'onedrive' => OneDriveStore(session()),
      'dropbox' => DropboxStore(session()),
      'webdav' => WebDavStore(folder: s('url'), user: s('user'), password: s('password')),
      's3' => S3Store(
          endpoint: s('endpoint'),
          region: s('region').isEmpty ? 'us-east-1' : s('region'),
          bucket: s('bucket'),
          accessKey: s('accessKey'),
          secretKey: s('secretKey'),
          prefix: s('prefix')),
      'folder' => FolderStore(s('path')),
      _ => throw RemoteException('provider: $provider'),
    };
  }

  /// Thử đồng bộ với cấu hình mới, thành công mới lưu. Ném [WrongPasswordException] nếu trên đó đã
  /// có dữ liệu khoá bằng mật khẩu khác.
  Future<void> connect(Map<String, Object?> c, String password) async {
    final r = await syncOnce(store: _open(c), local: vault.everything, password: password);
    await vault.setLocal(BackupService.passwordKey, password);
    await vault.setLocal(_configKey, c);
    await _done(r);
  }

  /// Ngắt kết nối. Bản trên đám mây vẫn còn.
  Future<void> disconnect() async {
    _timer?.cancel();
    await vault.setLocal(_configKey, null);
    state = SyncState.idle;
    error = lastSync = null;
    notifyListeners();
  }

  Future<void> run() async {
    if (state == SyncState.running) {
      _again = true;
      return;
    }
    final c = config;
    final password = vault.localValue(BackupService.passwordKey) as String?;
    if (c == null || password == null || vault.status != VaultStatus.unlocked) return;
    state = SyncState.running;
    notifyListeners();
    try {
      await _done(await syncOnce(store: _open(c), local: vault.everything, password: password, cached: _key));
    } on Object catch (e) {
      error = e;
      state = SyncState.failed;
      notifyListeners();
    }
    if (_again) {
      _again = false;
      unawaited(run());
    }
  }

  Future<void> _done(SyncResult r) async {
    _key = r.key;
    await vault.applySync(r.accounts);
    lastSync = DateTime.now();
    error = null;
    state = SyncState.idle;
    notifyListeners();
  }

  /// Đổi mật khẩu sao lưu. Nếu đang đồng bộ thì mã hoá lại bản trên đám mây ngay.
  Future<void> changePassword(String password) async {
    final c = config;
    final old = vault.localValue(BackupService.passwordKey) as String?;
    if (c != null && old != null && old != password) {
      final r = await syncOnce(
          store: _open(c), local: vault.everything, password: old, cached: _key, newPassword: password);
      await vault.setLocal(BackupService.passwordKey, password);
      await _done(r);
    } else {
      await vault.setLocal(BackupService.passwordKey, password);
    }
  }

  /// Tắt sao lưu tự động. Các tệp đã ghi vẫn còn.
  Future<void> clearPassword() => vault.setLocal(BackupService.passwordKey, null);

  @override
  void dispose() {
    _timer?.cancel();
    vault.removeListener(_onVault);
    super.dispose();
  }
}
