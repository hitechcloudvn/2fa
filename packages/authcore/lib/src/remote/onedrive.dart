import 'dart:convert';
import 'dart:typed_data';

import 'oauth.dart';
import 'remote_store.dart';

/// OneDrive, trong thư mục riêng của ứng dụng (Apps/HiTechCloud 2FA).
class OneDriveStore implements RemoteStore {
  OneDriveStore(this.session);
  final OAuthSession session;

  static final _item =
      'https://graph.microsoft.com/v1.0/me/drive/special/approot:/$remoteFileName';

  @override
  Future<RemoteBlob?> read() async {
    final meta = await session.request('GET', Uri.parse(_item), accept: {404});
    if (meta.statusCode == 404) return null;
    final etag = (jsonDecode(meta.body) as Map)['eTag'] as String?;
    final r = await session.request('GET', Uri.parse('$_item:/content'));
    return RemoteBlob(r.bodyBytes, revision: etag);
  }

  @override
  Future<void> write(Uint8List bytes, {RemoteBlob? previous}) => session.request(
      'PUT',
      Uri.parse('$_item:/content${previous == null ? '?@microsoft.graph.conflictBehavior=fail' : ''}'),
      headers: {
        'content-type': 'application/octet-stream',
        if (previous?.revision != null) 'if-match': previous!.revision!,
      },
      body: bytes);
}
