import 'dart:async';
import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'settings.dart';
import 'vault.dart';

/// Tự ghi bản sao lưu đã mã hoá mỗi khi dữ liệu đổi, giữ [keep] ngày gần nhất.
///
/// Trên Android, thư mục `backups/` nằm trong bản sao lưu của hệ điều hành, nên khi cài lại ứng
/// dụng các tệp này tự trở về và màn hình chào sẽ mời khôi phục.
class BackupService {
  BackupService(this.vault, this.settings) {
    vault.addListener(_onChange);
  }

  static const keep = 10;
  static const passwordKey = 'backupPassword', _markKey = 'backupMark';

  final Vault vault;
  final Settings settings;

  /// Lỗi của lần sao lưu gần nhất, null nếu lần đó thành công.
  final error = ValueNotifier<Object?>(null);
  int _seen = 0;
  bool _opened = false;
  Timer? _timer;
  DerivedKey? _derived;

  String? get password => vault.localValue(passwordKey) as String?;
  bool get enabled => password != null;

  /// Trên iOS là thư mục thấy được trong ứng dụng Tệp: chứng chỉ ký hết hạn hoặc bị thu hồi thì ứng dụng không mở
  /// được nữa, nhưng người dùng vẫn lấy được bản sao lưu ra.
  static Directory? _visible;
  static Directory defaultFolder(Directory dir) => _visible ?? Directory(p.join(dir.path, 'backups'));

  /// Từ đây ghi vào [folder], và dời các bản đang nằm trong [dir] sang.
  static Future<void> showIn(Directory? folder, Directory dir) async {
    _visible = null;
    if (folder == null) return;
    final old = defaultFolder(dir);
    try {
      await folder.create(recursive: true);
      for (final f in await list(old)) {
        var to = File(p.join(folder.path, p.basename(f.path)));
        if (await to.exists() && !listEquals(await to.readAsBytes(), await f.readAsBytes())) {
          to = File(p.join(folder.path, fileName(dateOf(f), _newMark())));
        }
        await f.copy(to.path);
        await f.delete();
      }
      _visible = folder;
    } on FileSystemException catch (e) {
      debugPrint('Không dời được thư mục sao lưu: $e');
    }
  }

  Directory get folder => settings.backupFolder == null
      ? defaultFolder(vault.dir)
      : Directory(settings.backupFolder!);

  void _onChange() {
    if (vault.status != VaultStatus.unlocked) {
      _timer?.cancel();
      _derived = null;
      _opened = false;
      return;
    }
    final opened = !_opened;
    _opened = true;
    if (!enabled) return;
    // Vừa mở khoá: lần trước có thể khoá hoặc tắt trước khi kịp sao lưu, hoặc sao lưu bị lỗi, nên soát theo mốc sửa.
    if (vault.revision == _seen && !(opened && vault.everything.any((a) => a.updatedAt > settings.lastBackup))) return;
    _seen = vault.revision;
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 3), () => unawaited(_quietly()));
  }

  Future<void> _quietly() async {
    // Xoá hết tài khoản rồi mới nhận ra mình nhầm: bản sao lưu cuối cùng còn nội dung phải còn đó.
    if (vault.accounts.isEmpty) return;
    try {
      await run();
    } on Object catch (e) {
      error.value = e;
    }
  }

  Future<Uint8List> encrypt(String password) async {
    // Lấy danh sách trước khi chờ tính khoá: kho mà khoá giữa chừng thì danh sách thành rỗng, và bản
    // sao lưu tốt sẽ bị đè bằng một bản trống.
    if (vault.status != VaultStatus.unlocked) throw StateError('Kho đang khoá');
    final accounts = vault.accounts;
    var key = _derived;
    if (key == null || key.password != password) key = await DerivedKey.create(password);
    if (vault.status == VaultStatus.unlocked) _derived = key;
    return BackupEnvelope.encrypt(accounts, key);
  }

  /// Ghi ngay một bản vào thư mục sao lưu.
  Future<File> run() async {
    final now = DateTime.now(), secret = password!;
    // Mỗi kho ghi tệp mang dấu riêng: hai máy dùng chung một thư mục, hay kho mới tạo sau khi cài lại, không được đè
    // bản sao lưu của nhau. Lấy dấu trước khi chờ, vì kho có thể khoá giữa chừng.
    var mark = vault.localValue(_markKey) as String?;
    final marking = mark == null ? vault.setLocal(_markKey, mark = _newMark()) : Future<void>.value();
    final (bytes, _) = await (encrypt(secret), marking).wait;
    await folder.create(recursive: true);
    final file = File(p.join(folder.path, fileName(now, mark)));
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(file.path);
    error.value = null;
    settings.lastBackup = now.millisecondsSinceEpoch;
    // Tệp không mang dấu là của bản trước 1.5.0.
    final own = RegExp('^hitechcloud-2fa-\\d{8}(-$mark)?\\.htc2fa\$');
    // Bản vừa ghi luôn được giữ, kể cả khi đồng hồ từng chạy sai và để lại các bản mang ngày tương lai.
    bool extra(File f) => own.hasMatch(p.basename(f.path)) && p.basename(f.path) != p.basename(file.path);
    for (final old in (await list(folder)).where(extra).skip(keep - 1)) {
      await old.delete();
    }
    return file;
  }

  static DateTime dateOf(File f) {
    final d = RegExp(r'(\d{4})(\d\d)(\d\d)').firstMatch(p.basename(f.path))!;
    return DateTime(int.parse(d[1]!), int.parse(d[2]!), int.parse(d[3]!));
  }

  static String fileName(DateTime t, [String? mark]) =>
      'hitechcloud-2fa-${t.year}${'${t.month}'.padLeft(2, '0')}${'${t.day}'.padLeft(2, '0')}${mark == null ? '' : '-$mark'}.htc2fa';

  static String _newMark() => newId().substring(0, 6);

  /// Các bản sao lưu do ứng dụng tự tạo, mới nhất trước.
  static Future<List<File>> list(Directory folder) async {
    if (!await folder.exists()) return const [];
    final pattern = RegExp(r'^hitechcloud-2fa-\d{8}(-[0-9a-f]{6})?\.htc2fa$');
    final found = [
      await for (final f in folder.list())
        if (f is File && pattern.hasMatch(p.basename(f.path))) (dateOf(f), await f.lastModified(), f)
    ]..sort((a, b) => a.$1 == b.$1 ? b.$2.compareTo(a.$2) : b.$1.compareTo(a.$1));
    return [for (final (_, _, f) in found) f];
  }

  void dispose() {
    _timer?.cancel();
    vault.removeListener(_onChange);
    error.dispose();
  }
}
