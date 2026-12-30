import 'dart:convert';
import 'dart:typed_data';

import 'oauth.dart';
import 'remote_store.dart';

/// Google Drive, trong thư mục ẩn dành riêng cho ứng dụng.
class GoogleDriveStore implements RemoteStore {
  GoogleDriveStore(this.session);
  final OAuthSession session;

  static const _api = 'https://www.googleapis.com';

  Future<(String, String)?> _find() async {
    final r = await session.request(
        'GET',
        Uri.parse('$_api/drive/v3/files').replace(queryParameters: {
          'spaces': 'appDataFolder',
          'q': "name = '$remoteFileName' and trashed = false",
          // Hai máy cùng tạo tệp lần đầu thì đều thống nhất dùng tệp cũ hơn.
          'orderBy': 'createdTime',
          'pageSize': '1',
          'fields': 'files(id,headRevisionId)',
        }));
    final files = (jsonDecode(r.body) as Map)['files'] as List;
    if (files.isEmpty) return null;
    return (files.first['id'] as String, files.first['headRevisionId'] as String? ?? '');
  }

  @override
  Future<RemoteBlob?> read() async {
    final f = await _find();
    if (f == null) return null;
    final r = await session.request('GET', Uri.parse('$_api/drive/v3/files/${f.$1}?alt=media'));
    return RemoteBlob(r.bodyBytes, fileId: f.$1, revision: f.$2);
  }

  @override
  Future<void> write(Uint8List bytes, {RemoteBlob? previous}) async {
    // Drive không có ghi kèm điều kiện, nên kiểm tra lại ngay trước khi ghi. Nếu vẫn lọt một lần
    // ghi xen, máy kia sẽ gộp lại ở lượt sau vì mỗi máy giữ đủ dữ liệu của mình.
    final now = await _find();
    if (now?.$1 != previous?.fileId || (now?.$2 ?? '') != (previous?.revision ?? '')) {
      throw RemoteConflict();
    }
    if (now != null) {
      await session.request('PATCH', Uri.parse('$_api/upload/drive/v3/files/${now.$1}?uploadType=media'),
          headers: {'content-type': 'application/octet-stream'}, body: bytes);
      return;
    }
    const b = 'hitechcloud2fa-boundary';
    final body = BytesBuilder()
      ..add(utf8.encode('--$b\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n'
          '${jsonEncode({'name': remoteFileName, 'parents': ['appDataFolder']})}\r\n'
          '--$b\r\nContent-Type: application/octet-stream\r\n\r\n'))
      ..add(bytes)
      ..add(utf8.encode('\r\n--$b--'));
    await session.request('POST', Uri.parse('$_api/upload/drive/v3/files?uploadType=multipart'),
        headers: {'content-type': 'multipart/related; boundary=$b'}, body: body.toBytes());
  }
}
