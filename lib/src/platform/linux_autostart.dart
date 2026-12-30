import 'dart:io';

import 'package:path/path.dart' as p;

/// Khởi động cùng máy trên Linux: một tệp trong thư mục autostart mà mọi môi trường làm việc đều đọc
/// (quy ước freedesktop.org), không cần quyền quản trị.
class LinuxAutostart {
  LinuxAutostart({Map<String, String>? environment, String? program})
      : _env = environment ?? Platform.environment,
        _program = program ?? Platform.resolvedExecutable;
  final Map<String, String> _env;
  final String _program;

  File get file {
    final config = _env['XDG_CONFIG_HOME'] ?? '';
    // Quy ước bỏ qua đường dẫn không bắt đầu từ gốc.
    final base = p.isAbsolute(config) ? config : p.join(_env['HOME'] ?? '/', '.config');
    return File(p.join(base, 'autostart', 'vn.hitechcloud.authenticator.desktop'));
  }

  Future<bool> get on async => file.exists();

  /// Trả về false khi không ghi được, ví dụ thư mục nhà chỉ đọc.
  Future<bool> set(bool on) async {
    try {
      if (!on) {
        if (await file.exists()) await file.delete();
        return true;
      }
      await file.parent.create(recursive: true);
      await file.writeAsString('[Desktop Entry]\n'
          'Type=Application\n'
          'Name=HiTechCloud 2FA\n'
          'Exec=${quote(_program)} --hidden\n'
          'Icon=vn.hitechcloud.authenticator\n'
          'Terminal=false\n'
          'X-GNOME-Autostart-enabled=true\n');
      return true;
    } on FileSystemException {
      return false;
    }
  }

  /// Đường dẫn trong dòng Exec: nằm trong ngoặc kép, ký tự đặc biệt có gạch chéo ngược đứng trước, và gạch
  /// chéo đó lại phải viết đôi vì cả tệp có thêm một lớp thoát nữa. Dấu % thì viết đôi.
  static String quote(String path) =>
      '"${path.replaceAllMapped(RegExp(r'[\\"`$]'), (m) => m[0] == r'\' ? r'\\\\' : '\\\\${m[0]}').replaceAll('%', '%%')}"';
}
