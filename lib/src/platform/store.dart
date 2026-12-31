import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

/// Bản cài từ Microsoft Store: Store tự cập nhật ứng dụng, và Windows dọn sạch dữ liệu khi gỡ.
bool isStore = false;

/// Bộ cài và gói Store đặt sẵn tiện ích trình duyệt cạnh ứng dụng.
final bundledExtension = Directory(p.join(p.dirname(Platform.resolvedExecutable), 'extension'));

/// Trang cập nhật của Microsoft Store.
const storeUpdates = 'ms-windows-store://downloadsandupdates';

/// Thư mục dữ liệu của bản Store, không dùng chung %APPDATA% với bản cài bằng tệp .exe.
///
/// Trong gói, Windows gộp %APPDATA% thật với một bản riêng: tệp mới nằm ở bản riêng, tệp cũ thì bị sửa
/// thẳng. Hai bản ứng dụng sẽ giữ hai nửa của một kho, có khi khoá một nơi mà kho một nẻo.
Directory storeRoot(String localAppData, String family) => Directory(p.join(localAppData, 'Packages', family, 'LocalState'));

/// Chuyển mọi tệp của ứng dụng sang [storeRoot]. Lần mở đầu tiên thì chép kho của bản cài thường sang,
/// để người đang dùng không thấy mất mã. Kho cũ để nguyên. Gọi trước khi đọc tệp nào.
Future<void> useStore(String family, {String? localAppData}) async {
  final local = localAppData ?? Platform.environment['LOCALAPPDATA'];
  if (family.isEmpty || local == null) return;
  isStore = true;
  final platform = PathProviderPlatform.instance, dir = Directory(p.join(storeRoot(local, family).path, 'Kho'));
  if (!await dir.exists()) {
    final old = await platform.getApplicationSupportPath(), part = Directory('${dir.path}.tam');
    if (await part.exists()) await part.delete(recursive: true);
    await part.create(recursive: true);
    if (old != null) await copyFolder(Directory(old), part, skip: const {'instance.lock'});
    // Đổi tên sau cùng: bị ngắt giữa chừng thì lần sau chép lại từ đầu, không dùng kho thiếu tệp.
    await part.rename(dir.path);
  }
  PathProviderPlatform.instance = _StorePaths(platform, dir.path);
}

/// Tiện ích trình duyệt ở chỗ cố định. Thư mục của gói đổi tên theo từng phiên bản, trình duyệt sẽ mất dấu.
/// [always] là chép cả khi chưa từng mở, nếu không thì chỉ làm mới bản đã chép.
Future<Directory> storeExtension(Directory bundled, Directory files, {bool always = true}) async {
  final dir = Directory(p.join(files.parent.path, 'extension'));
  if (await bundled.exists() && (always || await dir.exists())) await copyFolder(bundled, dir);
  return dir;
}

Future<void> copyFolder(Directory from, Directory to, {Set<String> skip = const {}}) async {
  if (!await from.exists()) return;
  await to.create(recursive: true);
  await for (final e in from.list(followLinks: false)) {
    final name = p.basename(e.path);
    if (skip.contains(name)) continue;
    if (e is Directory) await copyFolder(e, Directory(p.join(to.path, name)));
    // Đọc rồi ghi, không dùng copy: tệp trong gói là chỉ đọc, chép thẳng thì lần sau không ghi đè được.
    if (e is File) await File(p.join(to.path, name)).writeAsBytes(await e.readAsBytes(), flush: true);
  }
}

class _StorePaths extends PathProviderPlatform {
  _StorePaths(this._real, this._files);
  final PathProviderPlatform _real;
  final String _files;

  @override
  Future<String?> getApplicationSupportPath() async => _files;
  @override
  Future<String?> getTemporaryPath() => _real.getTemporaryPath();
  @override
  Future<String?> getApplicationDocumentsPath() => _real.getApplicationDocumentsPath();
  @override
  Future<String?> getApplicationCachePath() => _real.getApplicationCachePath();
  @override
  Future<String?> getDownloadsPath() => _real.getDownloadsPath();
}
