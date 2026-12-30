import 'dart:convert';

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
