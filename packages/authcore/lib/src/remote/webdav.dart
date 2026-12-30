import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'remote_store.dart';

/// WebDAV: Nextcloud, ownCloud, Synology, Koofr, pCloud...
class WebDavStore implements ProbeStore {
  WebDavStore({required String folder, required this.user, required this.password, this.fileName = remoteFileName, http.Client? client})
      : _folder = Uri.parse(folder.endsWith('/') ? folder : '$folder/'),
        _client = client ?? http.Client();

  final Uri _folder;
  final String user, password, fileName;
  final http.Client _client;

  Uri get _file => _folder.resolve(fileName);
  Map<String, String> get _auth =>
      {'authorization': 'Basic ${base64.encode(utf8.encode('$user:$password'))}'};

  // Xin bản không nén: Apache thêm "-gzip" vào ETag của bản nén rồi không nhận lại thẻ đó, nginx thì hạ thành thẻ yếu.
  @override
  Future<RemoteBlob?> read() async {
    final r = await send(_client, bodyRequest('GET', _file, {..._auth, 'accept-encoding': 'identity'}), accept: {404, 409});
    if (r.statusCode == 404 || r.statusCode == 409) return null;
    return RemoteBlob(r.bodyBytes, revision: r.headers['etag']);
  }

  @override
  Future<void> write(Uint8List bytes, {RemoteBlob? previous}) async {
    if (previous == null) await _makeFolders();
    final etag = previous?.revision;
    await send(
        _client,
        bodyRequest('PUT', _file, {
          ..._auth,
          'content-type': 'application/octet-stream',
          if (previous == null) 'if-none-match': '*',
          // Thẻ yếu (W/) không dùng được với If-Match.
          if (etag != null && !etag.startsWith('W/')) 'if-match': etag,
        }, bytes));
  }

  @override
  Future<void> delete() => send(_client, bodyRequest('DELETE', _file, _auth), accept: {404});

  /// Tạo lần lượt từng cấp thư mục. Bỏ qua lỗi: nếu thiếu thật, lệnh ghi sau đó sẽ báo.
  Future<void> _makeFolders() async {
    final parts = _folder.pathSegments.where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return;
    final last = _folder.replace(pathSegments: [...parts, '']);
    final r = await send(_client, bodyRequest('MKCOL', last, _auth), accept: {400, 403, 404, 405, 409});
    if (r.statusCode != 409) return;
    for (var i = 1; i <= parts.length; i++) {
      await send(_client, bodyRequest('MKCOL', _folder.replace(pathSegments: [...parts.take(i), '']), _auth),
          accept: {400, 403, 404, 405, 409});
    }
  }
}
