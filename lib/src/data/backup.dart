import 'dart:async';
import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'settings.dart';
import 'vault.dart';

/// Điều nên nhắc ở màn hình chính.
enum Reminder { copy, password }

/// Tự ghi bản sao lưu đã mã hoá khi dữ liệu đổi, theo lịch và số bản người dùng chọn.
///
/// Trên Android, thư mục `backups/` nằm trong bản sao lưu của hệ điều hành, nên khi cài lại ứng
/// dụng các tệp này tự trở về và màn hình chào sẽ mời khôi phục.
class BackupService {
  BackupService(this.vault, this.settings) {
    vault.addListener(_onChange);
  }

  static const passwordKey = 'backupPassword', _markKey = 'backupMark', _stateKey = 'backupState';

  final Vault vault;
  final Settings settings;

  /// Lỗi của lần sao lưu gần nhất, null nếu lần đó thành công.
  final error = ValueNotifier<Object?>(null);

  /// Lỗi riêng của thư mục thứ hai: ổ USB rút ra không được che mất việc bản chính vẫn ổn.
  final secondError = ValueNotifier<Object?>(null);
  List<Account>? _seen;
  Future<File>? _active;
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
      _derived = _seen = null;
      return;
    }
    if (!enabled) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (settings.passwordKnown == 0) settings.passwordKnown = now;
    if (settings.remindFrom == 0) settings.remindFrom = now;
    if (identical(vault.everything, _seen)) return;
    _seen = vault.everything;
    _plan();
  }

  /// Đặt lại giờ sao lưu, gọi khi dữ liệu hoặc lịch đổi.
  void _plan() {
    _timer?.cancel();
    final due = settings.lastBackup + settings.backupDays * Duration.millisecondsPerDay - DateTime.now().millisecondsSinceEpoch;
    // Kho chưa có dấu là chưa sao lưu lần nào, kể cả khi tuỳ chọn trên máy còn nhớ lần sao lưu của kho cũ.
    final wait = settings.backupDays == 0 || vault.localValue(_markKey) == null ? 0 : due.clamp(0, settings.backupDays * Duration.millisecondsPerDay);
    _timer = Timer(Duration(milliseconds: wait < 3000 ? 3000 : wait), () => unawaited(_quietly()));
  }

  void setSchedule(int days) {
    settings.backupDays = days;
    if (enabled && vault.status == VaultStatus.unlocked) _plan();
  }

  Map get _state => vault.localValue(_stateKey) as Map? ?? const {};

  /// Số tài khoản trong tệp [name], null nếu tệp có từ trước khi ứng dụng ghi lại số này.
  int? countOf(String name) => (_state['counts'] as Map?)?[name] as int?;

  Future<void> _quietly() async {
    // Xoá hết tài khoản rồi mới nhận ra mình nhầm: bản sao lưu cuối cùng còn nội dung phải còn đó.
    if (vault.status != VaultStatus.unlocked || !enabled || vault.accounts.isEmpty) return;
    try {
      final state = _state, age = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(settings.lastBackup));
      // Nội dung như cũ thì thôi, trừ khi tệp đã mất hoặc quá cũ.
      if (state['print'] == contentFingerprint(vault.accounts) &&
          age < const Duration(days: 25) &&
          await File(p.join(folder.path, state['file'] as String? ?? '')).exists()) {
        return;
      }
      if (vault.status == VaultStatus.unlocked && enabled) await run();
    } on Object catch (e) {
      error.value = e;
    }
  }

  /// [only] là các tài khoản cần có trong tệp, null là tất cả.
  Future<Uint8List> encrypt(String password, {List<Account>? only}) async {
    // Lấy danh sách trước khi chờ tính khoá: kho mà khoá giữa chừng thì danh sách thành rỗng, và bản
    // sao lưu tốt sẽ bị đè bằng một bản trống.
    if (vault.status != VaultStatus.unlocked) throw StateError('Kho đang khoá');
    final accounts = only ?? vault.accounts;
    var key = _derived;
    if (key == null || key.password != password) key = await DerivedKey.create(password, Kdf.strong());
    if (vault.status == VaultStatus.unlocked) _derived = key;
    return BackupEnvelope.encrypt(accounts, key);
  }

  /// Ghi ngay một bản vào thư mục sao lưu. Lần lượt từng cái, để bấm tay và lịch tự động không cùng ghi một tệp.
  Future<File> run() async {
    while (_active != null) {
      await _active!.then((_) {}, onError: (_) {});
    }
    final job = _active = _run();
    try {
      return await job;
    } finally {
      _active = null;
    }
  }

  Future<File> _run() async {
    final now = DateTime.now(), secret = password!, accounts = vault.accounts, state = _state;
    // Mỗi kho ghi tệp mang dấu riêng: hai máy dùng chung một thư mục, hay kho mới tạo sau khi cài lại, không được đè
    // bản sao lưu của nhau. Lấy dấu trước khi chờ, vì kho có thể khoá giữa chừng.
    var mark = vault.localValue(_markKey) as String?;
    final marking = mark == null ? vault.setLocal(_markKey, mark = _newMark()) : Future<void>.value();
    final (bytes, _) = await (encrypt(secret), marking).wait;
    await folder.create(recursive: true);
    final name = fileName(now, mark), file = await _put(folder, name, bytes);
    error.value = null;
    settings.lastBackup = now.millisecondsSinceEpoch;
    final counts = {...?(state['counts'] as Map?)?.cast<String, int>(), name: accounts.length};
    final left = await _prune(folder, mark, counts, name);
    await _second(name, bytes, mark, counts);
    if (vault.status == VaultStatus.unlocked) {
      await vault.setLocal(_stateKey, {
        'print': contentFingerprint(accounts),
        'file': name,
        'counts': {for (final f in left) p.basename(f.path): ?counts[p.basename(f.path)]},
      });
    }
    return file;
  }

  /// Ghi ra tệp tạm, đọc lại cho chắc rồi mới đổi tên đè lên bản cũ cùng ngày.
  static Future<File> _put(Directory folder, String name, Uint8List bytes) async {
    final file = File(p.join(folder.path, name)), tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    if (!listEquals(await tmp.readAsBytes(), bytes)) {
      throw FileSystemException(tr('Tệp vừa ghi đọc lại không giống', 'The file just written reads back differently'), tmp.path);
    }
    await tmp.rename(file.path);
    return file;
  }

  /// Xoá các bản cũ quá số được giữ, trả về các bản còn lại. Chỉ gọi khi bản mới đã nằm trên đĩa.
  Future<List<File>> _prune(Directory folder, String mark, Map<String, int> counts, String fresh) async {
    // Tệp không mang dấu là của bản trước 1.5.0.
    final own = RegExp('^hitechcloud-2fa-\\d{8}(-$mark)?\\.htc2fa\$');
    final all = [for (final f in await list(folder)) if (own.hasMatch(p.basename(f.path))) f];
    // Bản vừa ghi đứng đầu nên luôn được giữ, kể cả khi đồng hồ từng chạy sai và để lại các bản mang ngày tương lai.
    bool isFresh(File f) => p.basename(f.path) == fresh;
    final mine = [...all.where(isFresh), ...all.where((f) => !isFresh(f))];
    int count(File f) => counts[p.basename(f.path)] ?? 0;
    // Lỡ xoá phần lớn tài khoản mà vài tuần sau mới biết: bản đầy đủ nhất trong 90 ngày không bị dọn.
    final limit = DateTime.now().subtract(const Duration(days: 90));
    final fullest = mine.where((f) => dateOf(f).isAfter(limit)).fold<File?>(null, (m, f) => m == null || count(f) > count(m) ? f : m);
    final left = <File>[];
    for (final (i, f) in mine.indexed) {
      i < settings.backupKeep || (f == fullest && count(f) > 0) ? left.add(f) : await f.delete();
    }
    return left;
  }

  Future<void> _second(String name, Uint8List bytes, String mark, Map<String, int> counts) async {
    final path = settings.backupFolder2;
    if (path == null) return secondError.value = null;
    try {
      final to = Directory(path);
      // Không tự tạo: ổ rời chưa cắm mà tạo thư mục thì bản sao lưu nằm nhầm trên ổ chính.
      if (!await to.exists()) throw RemoteException(tr('Không thấy thư mục {0}', 'Folder not found: {0}', [path]));
      await _put(to, name, bytes);
      await _prune(to, mark, counts, name);
      settings.lastBackup2 = DateTime.now().millisecondsSinceEpoch;
      secondError.value = null;
    } on Object catch (e) {
      secondError.value = e;
    }
  }

  /// Điều nên nhắc lúc này. Hỏi mật khẩu trước, vì quên mật khẩu thì bản sao nào cũng vô dụng.
  Reminder? get reminder {
    if (vault.status != VaultStatus.unlocked || !enabled || vault.accounts.isEmpty) return null;
    final now = DateTime.now().millisecondsSinceEpoch;
    bool old(int since, int days) => days > 0 && since > 0 && now - since > days * Duration.millisecondsPerDay;
    if (now < settings.remindSnooze) return null;
    if (old(settings.passwordKnown, settings.passwordRemind)) return Reminder.password;
    final copied = [settings.remindFrom, settings.lastExport, settings.lastBackup2].reduce((a, b) => a > b ? a : b);
    return vault.localValue('sync') == null && old(copied, settings.copyRemind) ? Reminder.copy : null;
  }

  void snooze() => settings.remindSnooze = DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch;
  void remembered() => settings.passwordKnown = DateTime.now().millisecondsSinceEpoch;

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
    secondError.dispose();
  }
}
