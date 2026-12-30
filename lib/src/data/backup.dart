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
  static const passwordKey = 'backupPassword';

  final Vault vault;
  final Settings settings;

  /// Lỗi của lần sao lưu gần nhất, null nếu lần đó thành công.
  final error = ValueNotifier<Object?>(null);
  int _seen = 0;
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
        final to = File(p.join(folder.path, p.basename(f.path)));
        if (!await to.exists()) await f.copy(to.path);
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
      return;
    }
    if (!enabled || vault.revision == _seen) return;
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
    final now = DateTime.now();
    final bytes = await encrypt(password!);
    await folder.create(recursive: true);
    final file = File(p.join(folder.path, fileName(now)));
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(file.path);
    error.value = null;
    settings.lastBackup = now.millisecondsSinceEpoch;
    for (final old in (await list(folder)).skip(keep)) {
      await old.delete();
    }
    return file;
  }

  static DateTime dateOf(File f) {
    final d = RegExp(r'(\d{4})(\d\d)(\d\d)').firstMatch(p.basename(f.path))!;
    return DateTime(int.parse(d[1]!), int.parse(d[2]!), int.parse(d[3]!));
  }

  static String fileName(DateTime t) =>
      'hitechcloud-2fa-${t.year}${'${t.month}'.padLeft(2, '0')}${'${t.day}'.padLeft(2, '0')}.htc2fa';

  /// Các bản sao lưu do ứng dụng tự tạo, mới nhất trước.
  static Future<List<File>> list(Directory folder) async {
    if (!await folder.exists()) return const [];
    final pattern = RegExp(r'^hitechcloud-2fa-\d{8}\.htc2fa$');
    return [
      await for (final f in folder.list())
        if (f is File && pattern.hasMatch(p.basename(f.path))) f
    ]..sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
  }

  void dispose() {
    _timer?.cancel();
    vault.removeListener(_onChange);
    error.dispose();
  }
}
