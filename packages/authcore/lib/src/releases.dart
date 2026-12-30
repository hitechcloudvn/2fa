import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// Bản phát hành chính thức mới nhất trên GitHub. Ném lỗi khi không hỏi được.
Future<(String version, String page)> latestRelease(http.Client client) async {
  final r = await client.get(Uri.parse('https://api.github.com/repos/hitechcloudvn/2fa/releases/latest'),
      headers: const {'accept': 'application/vnd.github+json'}).timeout(const Duration(seconds: 12));
  if (r.statusCode != 200) throw http.ClientException('HTTP ${r.statusCode}');
  final tag = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['tag_name'] as String;
  if (!RegExp(r'^v\d+(\.\d+)*$').hasMatch(tag)) throw FormatException(tag);
  // Tự ghép địa chỉ từ số phiên bản đã soát, không mở thứ máy chủ trả về.
  return (tag.substring(1), 'https://github.com/hitechcloudvn/2fa/releases/tag/$tag');
}

/// Tệp cài của từng hệ điều hành trên trang phát hành. iOS phải ký lại trước khi cài nên không có ở đây.
const installers = {
  'android': 'hitechcloud-2fa-android.apk',
  'linux': 'hitechcloud-2fa-linux-x64.deb',
  'macos': 'hitechcloud-2fa-macos.dmg',
  'windows': 'hitechcloud-2fa-windows-setup.exe',
};

String installerUrl(String version, String file) =>
    'https://github.com/hitechcloudvn/2fa/releases/download/v$version/$file';

/// Tải [file] của bản [version] về [to], đối chiếu với `SHA256SUMS`. Sai hoặc dở dang thì xoá và ném lỗi.
Future<void> downloadInstaller(http.Client client, String version, String file, File to, {void Function(double)? onProgress}) async {
  final sums = await client.get(Uri.parse(installerUrl(version, 'SHA256SUMS'))).timeout(const Duration(seconds: 20));
  if (sums.statusCode != 200) throw http.ClientException('HTTP ${sums.statusCode}');
  final wanted = RegExp('^([0-9a-f]{64}) [ *]${RegExp.escape(file)}\$', multiLine: true).firstMatch(sums.body)?.group(1);
  if (wanted == null) throw const FormatException('SHA256SUMS');
  final r = await client.send(http.Request('GET', Uri.parse(installerUrl(version, file)))).timeout(const Duration(seconds: 20));
  if (r.statusCode != 200) throw http.ClientException('HTTP ${r.statusCode}');
  final total = r.contentLength ?? 0, out = await to.open(mode: FileMode.write);
  var done = 0;
  try {
    try {
      await for (final chunk in r.stream.timeout(const Duration(seconds: 30))) {
        await out.writeFrom(chunk);
        done += chunk.length;
        if (total > 0) onProgress?.call((done / total).clamp(0, 1));
      }
    } finally {
      await out.close();
    }
    if ('${await sha256.bind(to.openRead()).first}' != wanted) throw const FormatException('SHA-256');
  } on Object {
    await to.delete();
    rethrow;
  }
}

/// So từng số: 1.10.0 mới hơn 1.9.9.
bool isNewer(String version, String than) {
  List<int> parts(String v) => [for (final p in v.split('+').first.split('.')) int.tryParse(p) ?? 0];
  final a = parts(version), b = parts(than);
  for (var i = 0; i < a.length || i < b.length; i++) {
    final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}
