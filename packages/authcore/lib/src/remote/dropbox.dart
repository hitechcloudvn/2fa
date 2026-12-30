import 'dart:convert';
import 'dart:typed_data';

import '../messages.dart';
import 'oauth.dart';
import 'remote_store.dart';

/// Dropbox, quyền "App folder": chỉ thấy thư mục riêng của ứng dụng.
class DropboxStore implements RemoteStore {
  DropboxStore(this.session);
  final OAuthSession session;

  @override
  Future<RemoteBlob?> read() async {
    final r = await session.request('POST', Uri.parse('https://content.dropboxapi.com/2/files/download'),
        headers: {'dropbox-api-arg': jsonEncode({'path': '/$remoteFileName'})}, accept: {409});
    if (r.statusCode == 409) {
      if (r.body.contains('not_found')) return null;
      throw RemoteException(tr('Dropbox báo lỗi: ${r.body}', 'Dropbox returned an error: ${r.body}'), status: 409);
    }
    final meta = jsonDecode(r.headers['dropbox-api-result']!) as Map;
    return RemoteBlob(r.bodyBytes, revision: meta['rev'] as String);
  }

  @override
  Future<void> write(Uint8List bytes, {RemoteBlob? previous}) => session.request(
      'POST', Uri.parse('https://content.dropboxapi.com/2/files/upload'),
      headers: {
        'content-type': 'application/octet-stream',
        'dropbox-api-arg': jsonEncode({
          'path': '/$remoteFileName',
          'mode': previous == null ? 'add' : {'.tag': 'update', 'update': previous.revision},
          'autorename': false,
          'mute': true,
        }),
      },
      body: bytes);
}
