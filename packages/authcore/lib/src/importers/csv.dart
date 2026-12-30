import 'importer.dart';
import 'json_formats.dart';

const _totpColumns = ['login_totp', 'otpauth', 'totp', 'otp', 'otp_auth', 'otpurl', 'otpsecret', 'otp secret'];
const _nameColumns = ['name', 'title', 'issuer'];
const _userColumns = ['login_username', 'username', 'user', 'account', 'email', 'login'];

/// CSV của trình quản lý mật khẩu: Apple Passwords, 1Password, Bitwarden, KeePassXC, Proton Pass...
/// Chỉ đọc cột mã 2FA, tên và tài khoản; không giữ mật khẩu. Trả về null nếu không có cột 2FA.
ImportResult? importCsv(String text) {
  // Excel ngăn ô bằng dấu chấm phẩy ở những nước dùng dấu phẩy thập phân, hoặc bằng tab.
  for (final separator in const [',', ';', '\t']) {
    final r = _importCsv(parseCsv(text, separator));
    if (r != null) return r;
  }
  return null;
}

ImportResult? _importCsv(List<List<String>> rows) {
  if (rows.isEmpty) return null;
  final header = [for (final h in rows.first) h.trim().toLowerCase()];
  int find(List<String> names) => names.map(header.indexOf).firstWhere((i) => i >= 0, orElse: () => -1);
  final totp = find(_totpColumns), name = find(_nameColumns), user = find(_userColumns);
  if (totp < 0) return null;
  final tags = find(const ['tags']);
  final c = ImportCollector();
  for (final row in rows.skip(1)) {
    String at(int i) => i >= 0 && i < row.length ? row[i].trim() : '';
    if (at(totp).isEmpty) continue;
    c.add(at(name), () => accountFromTotpField(at(totp), issuer: at(name), name: at(user)).copyWith(
        tags: [for (final t in at(tags).split(RegExp('[;,]'))) if (t.trim().isNotEmpty) t.trim()]));
  }
  return c.finish('CSV');
}

/// CSV theo RFC 4180: ô có dấu ngoặc kép, xuống dòng trong ô, `""` là một dấu ngoặc. Dấu ngoặc giữa ô chỉ là chữ,
/// nếu coi là mở ngoặc thì một cái lẻ như `27" LG` nuốt cả phần còn lại của tệp.
List<List<String>> parseCsv(String text, [String separator = ',']) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  void endCell() {
    row.add(cell.toString());
    cell.clear();
  }

  void endRow() {
    endCell();
    if (row.length > 1 || row.first.isNotEmpty) rows.add(row);
    row = [];
  }

  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (quoted) {
      if (ch != '"') {
        cell.write(ch);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (ch == '"' && '$cell'.trim().isEmpty) {
      cell.clear();
      quoted = true;
    } else if (ch == separator) {
      endCell();
    } else if (ch == '\n') {
      endRow();
    } else if (ch != '\r') {
      cell.write(ch);
    }
  }
  endRow();
  return rows;
}
