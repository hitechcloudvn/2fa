import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:authcore/authcore.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:relay/relay.dart';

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
      throw RemoteException(tr('Không thấy thư mục {0}', 'Folder not found: {0}', [_file.parent.path]));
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

/// Một dòng trong lịch sử đồng bộ. [times] là số lần giống hệt liền nhau.
typedef SyncEntry = ({DateTime time, bool pulled, bool pushed, String? error, int times});

/// Đồng bộ kho với nơi lưu người dùng đã chọn. Cấu hình nằm trong phần mã hoá của kho.
class SyncService extends ChangeNotifier {
  SyncService(this.vault) {
    vault.addListener(_onVault);
  }

  static const _configKey = 'sync', _pendingKey = 'pendingBackupPassword';

  /// Tuỳ chọn và lịch sử của riêng máy này. Để ngoài [_configKey] vì cấu hình đó được gửi sang máy khác khi ghép nối.
  static const _optionsKey = 'syncOptions', _logKey = 'syncLog', _logMax = 20;
  final Vault vault;

  SyncState state = SyncState.idle;
  Object? error;
  DerivedKey? _key;
  Timer? _timer;
  int _seen = 0;
  bool _wasUnlocked = false, _again = false;

  /// Đổi mỗi khi khoá, ngắt hoặc nối lại, để vòng nghe cũ tự dừng.
  int _session = 0;
  bool _listening = false;
  RelayServer? _hub;

  /// Cổng của trạm đồng bộ, khi máy tính này giữ kho cho các máy khác trong mạng nội bộ.
  static const hubPort = 47261;

  Map<String, Object?>? get config => (vault.localValue(_configKey) as Map?)?.cast();
  String? get provider => config?['provider'] as String?;
  bool get enabled => config != null;

  Map get _options => vault.localValue(_optionsKey) as Map? ?? const {};

  /// Tạm dừng thì chỉ đồng bộ khi người dùng bấm.
  bool get paused => _options['paused'] == true;

  /// Số phút giữa hai lần. 0 là ngay khi có thay đổi.
  int get every => _options['every'] as int? ?? 0;
  DateTime? get lastSync => switch (_options['last']) { final int t => DateTime.fromMillisecondsSinceEpoch(t), _ => null };

  Future<void> setOptions({bool? paused, int? every}) async {
    await vault.setLocal(_optionsKey, {..._options, 'paused': paused ?? this.paused, 'every': every ?? this.every});
    // Vòng nghe đang chạy theo tuỳ chọn cũ thì dừng lại.
    _session++;
    _timer?.cancel();
    notifyListeners();
    unawaited(auto());
  }

  /// Mới nhất trước.
  List<SyncEntry> get log => [
        for (final e in (vault.localValue(_logKey) as List? ?? const []).reversed)
          if (e case {'t': final int t})
            (
              time: DateTime.fromMillisecondsSinceEpoch(t),
              pulled: e['in'] == true,
              pushed: e['out'] == true,
              error: e['e'] as String?,
              times: e['n'] as int? ?? 1
            ),
      ];

  Future<void> _log({bool pulled = false, bool pushed = false, String? error}) async {
    if (vault.status != VaultStatus.unlocked) return;
    final list = [...vault.localValue(_logKey) as List? ?? const []], last = list.lastOrNull as Map?;
    final entry = {'t': DateTime.now().millisecondsSinceEpoch, if (pulled) 'in': true, if (pushed) 'out': true, 'e': ?error};
    // Những lần không có gì mới, hoặc cùng một lỗi lặp lại, gộp thành một dòng.
    if (last != null && !pulled && !pushed && last['in'] == null && last['out'] == null && last['e'] == error) {
      list.removeLast();
      entry['n'] = (last['n'] as int? ?? 1) + 1;
    }
    list.add(entry);
    await vault.setLocal(_logKey, list.length > _logMax ? list.sublist(list.length - _logMax) : list);
  }

  /// Đồng bộ nếu tới lượt theo tuỳ chọn. Gọi khi mở khoá, khi có thay đổi và khi quay lại ứng dụng.
  Future<void> auto() async {
    if (!enabled || vault.status != VaultStatus.unlocked || paused) return;
    final gap = Duration(minutes: every), since = lastSync == null ? gap : DateTime.now().difference(lastSync!);
    // Đồng hồ bị chỉnh lùi thì lần cuối nằm ở tương lai: cứ đồng bộ.
    if (since < gap && !since.isNegative) return _schedule(gap - since);
    await run();
    if (every > 0) _schedule(state == SyncState.failed ? Duration(minutes: every > 15 ? 15 : every) : gap);
  }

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
      _session++;
    }
    _wasUnlocked = unlocked;
  }

  void _schedule(Duration delay) {
    if (!enabled) return;
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(auto()));
  }

  RemoteStore _open(Map<String, Object?> c, {String fileName = remoteFileName}) {
    String s(String k) => c[k] as String? ?? '';
    final provider = s('provider');
    var mine = jsonEncode(c);
    OAuthSession session() => OAuthSession(
          oauthConfig(provider) ??
              (throw RemoteException(tr('Bản dựng này chưa hỗ trợ {0}', '{0} is not available in this build', [provider]))),
          OAuthToken.fromJson((c['token'] as Map).cast()),
          onRefresh: (t) async {
            // Chỉ lưu khi kho vẫn dùng đúng cấu hình này: lượt chạy cũ mà về muộn sau khi nối nơi khác thì không được
            // ghi đè, và cấu hình đang nối thử thì [connect] tự lưu khi thành công.
            final current = vault.status == VaultStatus.unlocked && jsonEncode(config) == mine;
            c['token'] = t.toJson();
            mine = jsonEncode(c);
            if (current) await vault.setLocal(_configKey, c);
          },
        );
    return switch (provider) {
      'google' => GoogleDriveStore(session()),
      'onedrive' => OneDriveStore(session()),
      'dropbox' => DropboxStore(session()),
      'webdav' => WebDavStore(folder: s('url'), user: s('user'), password: s('password'), fileName: fileName),
      's3' => S3Store(
          endpoint: s('endpoint'),
          region: s('region').isEmpty ? 'us-east-1' : s('region'),
          bucket: s('bucket'),
          accessKey: s('accessKey'),
          secretKey: s('secretKey'),
          prefix: s('prefix'),
          fileName: fileName),
      'relay' => RelayStore(url: s('url'), id: s('id'), secret: s('secret'), key: s('key')),
      'hub' => RelayStore(url: 'http://127.0.0.1:$hubPort', id: s('id'), secret: s('secret'), key: s('key')),
      'folder' => FolderStore(s('path')),
      _ => throw RemoteException('provider: $provider'),
    };
  }

  /// Kiểm tra máy chủ WebDAV hoặc S3 có đọc, ghi, xoá được không. Trả về true nếu ở đó đã có dữ liệu đồng bộ.
  Future<bool> test(Map<String, Object?> c) => probeStore((name) => _open(c, fileName: name) as ProbeStore);

  /// Thử đồng bộ với cấu hình mới, thành công mới lưu. Ném [WrongPasswordException] nếu trên đó đã
  /// có dữ liệu khoá bằng mật khẩu khác.
  Future<void> connect(Map<String, Object?> c, String password) async {
    _checkUnlocked();
    await _prepare(c);
    final r = await syncOnce(store: _open(c), local: vault.everything, password: password);
    _checkUnlocked();
    await vault.setLocal(BackupService.passwordKey, password);
    await vault.setLocal(_configKey, c);
    await _done(r);
  }

  /// Mở trạm đồng bộ nếu chính máy này là trạm. Trạm chạy tới khi ngắt kết nối hoặc tắt ứng dụng, kể cả
  /// lúc ứng dụng đang khoá: nó chỉ giữ bản mã.
  Future<void> _prepare(Map<String, Object?> c) async {
    if (c['provider'] != 'hub' || _hub != null) return;
    final hub = RelayServer(
        storage: await Directory(p.join(vault.dir.path, 'hub')).create(recursive: true), onlyGroup: c['id']! as String);
    try {
      await hub.start(InternetAddress.anyIPv4, hubPort);
    } on SocketException {
      throw RemoteException(tr('Cổng {0} đang bị ứng dụng khác dùng', 'Port {0} is used by another app', [hubPort]));
    }
    _hub = hub;
  }

  /// Máy chủ chuyển tiếp báo ngay khi máy khác vừa ghi, nên không phải đợi tới lượt đồng bộ sau.
  Future<void> _listen() async {
    final c = config;
    if (_listening || c == null || paused || every > 0 || !const {'relay', 'hub'}.contains(c['provider'])) return;
    _listening = true;
    final session = _session, store = _open(c) as RelayStore;
    String? seen;
    while (session == _session) {
      try {
        final revision = (await store.read())?.revision;
        if (session != _session) break;
        if (seen != null && revision != seen) await run();
        seen = revision;
        if (revision != null) {
          await store.changed(revision);
          continue;
        }
      } on Object {
        // Mất mạng hoặc máy chủ nghỉ: lát nữa thử lại.
      }
      await Future<void>.delayed(const Duration(seconds: 20));
    }
    store.close();
    _listening = false;
    if (vault.status == VaultStatus.unlocked && enabled) unawaited(_listen());
  }

  void _checkUnlocked() {
    if (vault.status != VaultStatus.unlocked) {
      throw RemoteException(tr('Ứng dụng đã khoá giữa chừng, hãy thử lại', 'The app was locked midway, please try again'));
    }
  }

  /// Ngắt kết nối. Bản trên đám mây vẫn còn.
  Future<void> disconnect() async {
    _timer?.cancel();
    _session++;
    await _hub?.close();
    _hub = null;
    await vault.setLocal(_configKey, null);
    await vault.setLocal(_optionsKey, null);
    await vault.setLocal(_logKey, null);
    state = SyncState.idle;
    error = null;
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
      await _prepare(c);
      await _done(await _syncOrRecover(c, password));
    } on Object catch (e) {
      error = e;
      state = SyncState.failed;
      notifyListeners();
      await _log(error: e is FormatException ? e.message : '$e'.substring(0, min(300, '$e'.length))).catchError((Object _) {});
    }
    if (_again) {
      _again = false;
      unawaited(run());
    }
  }

  /// Lần đổi mật khẩu trước có thể đã đẩy bản mới lên mà chưa kịp lưu xuống máy.
  Future<SyncResult> _syncOrRecover(Map<String, Object?> c, String password) async {
    try {
      return await syncOnce(store: _open(c), local: vault.everything, password: password, cached: _key);
    } on WrongPasswordException {
      final pending = vault.localValue(_pendingKey) as String?;
      if (pending == null) rethrow;
      final r = await syncOnce(store: _open(c), local: vault.everything, password: pending);
      _checkUnlocked();
      await vault.setLocal(BackupService.passwordKey, pending);
      await vault.setLocal(_pendingKey, null);
      return r;
    }
  }

  Future<void> _done(SyncResult r) async {
    if (vault.status != VaultStatus.unlocked) {
      state = SyncState.idle;
      notifyListeners();
      return;
    }
    _key = r.key;
    await vault.applySync(r.accounts);
    await vault.setLocal(_optionsKey, {..._options, 'last': DateTime.now().millisecondsSinceEpoch});
    await _log(pulled: r.pulled, pushed: r.pushed);
    error = null;
    state = SyncState.idle;
    notifyListeners();
    unawaited(_listen());
  }

  /// Đổi mật khẩu sao lưu. Nếu đang đồng bộ thì mã hoá lại bản trên đám mây ngay.
  Future<void> changePassword(String password) async {
    final c = config;
    var old = vault.localValue(BackupService.passwordKey) as String?;
    if (c != null && old != null && vault.localValue(_pendingKey) != null) {
      // Lần đổi trước còn dang dở: biết chắc trên đó đang dùng mật khẩu nào đã, đừng ghi đè mất mật khẩu đang chờ.
      await _done(await _syncOrRecover(c, old));
      _checkUnlocked();
      old = vault.localValue(BackupService.passwordKey) as String?;
    }
    if (c != null && old != null && old != password) {
      await vault.setLocal(_pendingKey, password);
      final r = await syncOnce(
          store: _open(c), local: vault.everything, password: old, cached: _key, newPassword: password);
      _checkUnlocked();
      await vault.setLocal(BackupService.passwordKey, password);
      await vault.setLocal(_pendingKey, null);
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
    _session++;
    unawaited(_hub?.close());
    vault.removeListener(_onVault);
    super.dispose();
  }
}
