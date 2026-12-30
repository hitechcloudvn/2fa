import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

Uint8List b(String s) => utf8.encode(s);
final far = DateTime.now().millisecondsSinceEpoch + 3600000;

OAuthSession session(http.Client c, {int? expiresAt, Future<void> Function(OAuthToken)? onRefresh}) => OAuthSession(
    OAuthConfig.google('cid', clientSecret: 'cs'), OAuthToken('tok', 'ref', expiresAt ?? far),
    client: c, onRefresh: onRefresh);

/// Kịch bản chung mà mọi nơi lưu đều phải qua.
Future<void> contract(RemoteStore s, {bool conditional = true}) async {
  expect(await s.read(), isNull);
  await s.write(b('một'));
  final one = await s.read();
  expect(utf8.decode(one!.bytes), 'một');
  await s.write(b('hai'), previous: one);
  final two = await s.read();
  expect(utf8.decode(two!.bytes), 'hai');
  if (conditional) {
    await expectLater(s.write(b('ghi đè nhầm'), previous: one), throwsA(isA<RemoteConflict>()));
    await expectLater(s.write(b('tạo trùng')), throwsA(isA<RemoteConflict>()));
    expect(utf8.decode((await s.read())!.bytes), 'hai');
  }
}

/// Máy chủ Google Drive giả lập, đủ các lệnh ứng dụng dùng.
MockClient fakeDrive() {
  Uint8List? data;
  var rev = 0;
  return MockClient((r) async {
    expect(r.headers['authorization'], 'Bearer tok');
    if (r.method == 'GET' && r.url.path == '/drive/v3/files') {
      expect(r.url.queryParameters['spaces'], 'appDataFolder');
      return http.Response(jsonEncode({'files': [if (data != null) {'id': 'f1', 'headRevisionId': '$rev'}]}), 200);
    }
    if (r.method == 'GET') return http.Response.bytes(data!, 200);
    if (r.method == 'POST') {
      final text = utf8.decode(r.bodyBytes);
      expect(text, contains('"parents":["appDataFolder"]'));
      data = b(text.split('\r\n\r\n')[2].split('\r\n--').first);
    } else {
      data = r.bodyBytes;
    }
    rev++;
    return http.Response('{}', 200);
  });
}

void main() {
  test('Google Drive', () => contract(GoogleDriveStore(session(fakeDrive()))));

  test('OneDrive', () {
    Uint8List? data;
    var rev = 0;
    return contract(OneDriveStore(session(MockClient((r) async {
      expect(r.url.path, contains('/me/drive/special/approot:/hitechcloud-2fa.htc2fa'));
      if (r.method == 'PUT') {
        if (r.url.query.contains('conflictBehavior=fail') && data != null) return http.Response('', 409);
        if (r.headers['if-match'] != null && r.headers['if-match'] != '$rev') return http.Response('', 412);
        data = r.bodyBytes;
        rev++;
        return http.Response('{}', 201);
      }
      if (data == null) return http.Response('', 404);
      return r.url.path.endsWith('/content') ? http.Response.bytes(data!, 200) : http.Response('{"eTag":"$rev"}', 200);
    }))));
  });

  test('Dropbox', () {
    Uint8List? data;
    var rev = 0;
    return contract(DropboxStore(session(MockClient((r) async {
      final arg = jsonDecode(r.headers['dropbox-api-arg']!) as Map;
      if (r.url.path.endsWith('download')) {
        return data == null
            ? http.Response('{"error_summary":"path/not_found/"}', 409)
            : http.Response.bytes(data!, 200, headers: {'dropbox-api-result': '{"rev":"$rev"}'});
      }
      final mode = arg['mode'];
      if (mode is Map ? mode['update'] != '$rev' : data != null) return http.Response('{}', 409);
      data = r.bodyBytes;
      rev++;
      return http.Response('{}', 200);
    }))));
  });

  test('mã truy cập hết hạn thì tự làm mới một lần và lưu lại', () async {
    OAuthToken? saved;
    var refreshes = 0;
    final s = session(MockClient((r) async {
      if (r.url.host == 'oauth2.googleapis.com') {
        refreshes++;
        expect(r.bodyFields, {'grant_type': 'refresh_token', 'refresh_token': 'ref', 'client_id': 'cid', 'client_secret': 'cs'});
        return http.Response('{"access_token":"new","expires_in":3600}', 200);
      }
      return http.Response('', r.headers['authorization'] == 'Bearer new' ? 200 : 401);
    }), onRefresh: (t) async => saved = t);
    expect((await s.request('GET', Uri.parse('https://x/'))).statusCode, 200);
    expect([refreshes, saved!.accessToken, saved!.refreshToken], [1, 'new', 'ref']);
  });

  test('đăng nhập OAuth: PKCE và kiểm tra state', () async {
    final r = OAuthRequest(OAuthConfig.google('cid'), 'http://127.0.0.1:1/');
    final q = r.url.queryParameters;
    expect([q['code_challenge_method'], q['scope'], q['client_id']], ['S256', 'https://www.googleapis.com/auth/drive.appdata', 'cid']);
    await expectLater(r.finish(Uri.parse('http://127.0.0.1:1/?code=c&state=giả')), throwsA(isA<RemoteException>()));
    final t = await r.finish(Uri.parse('http://127.0.0.1:1/?code=c&state=${Uri.encodeComponent(r.state)}'),
        client: MockClient((req) async {
      expect([req.bodyFields['code'], req.bodyFields['code_verifier']], ['c', r.verifier]);
      return http.Response('{"access_token":"a","refresh_token":"r","expires_in":10}', 200);
    }));
    expect([t.accessToken, t.expired], ['a', true]);
  });

  test('chữ ký S3 khớp ví dụ trong tài liệu AWS', () {
    final s = S3Store(
        endpoint: 'https://examplebucket.s3.amazonaws.com', region: 'us-east-1', bucket: '', accessKey: 'AKIAIOSFODNN7EXAMPLE',
        secretKey: 'wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY', clock: () => DateTime.utc(2013, 5, 24));
    final h = s.signV4('GET', Uri.parse('https://examplebucket.s3.amazonaws.com/test.txt'), const [], {'range': 'bytes=0-9'});
    expect(h['authorization'], endsWith('Signature=f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41'));
  });

  test('lỗi mạng thành thông báo đọc được', () async {
    final s = WebDavStore(folder: 'https://x.vn/dav', user: 'u', password: 'p',
        client: MockClient((_) async => throw const SocketException('mất mạng')));
    await expectLater(s.read(), throwsA(isA<RemoteException>()));
  });

  // Chạy với máy chủ thật: tool/remote_integration.sh
  final dav = Platform.environment['TEST_WEBDAV'], s3 = Platform.environment['TEST_S3'];
  test('WebDAV thật', () async {
    WebDavStore open(String pw) => WebDavStore(folder: '$dav/a/b c/2fa', user: 'u', password: pw);
    await contract(open('p'), conditional: false);
    await expectLater(open('sai').read(), throwsA(isA<RemoteException>().having((e) => e.isAuth, 'isAuth', true)));
  }, skip: dav == null ? 'cần TEST_WEBDAV' : false);
  test('S3 thật', () async {
    S3Store open(String secret) => S3Store(endpoint: s3!, region: 'us-east-1', bucket: 'kho', accessKey: 'ACCESSKEYTEST0001', secretKey: secret, prefix: 'thư mục/2fa');
    await contract(open('secretkeytest0001'), conditional: false);
    await expectLater(open('sai').read(), throwsA(isA<RemoteException>().having((e) => e.isAuth, 'isAuth', true)));
  }, skip: s3 == null ? 'cần TEST_S3' : false);

  test('thử S3: tệp nháp được ghi, đọc lại và xoá; mỗi lệnh đều có chữ ký; tệp đồng bộ không bị đụng', () async {
    final files = <String, Uint8List>{'/kho/2fa/$remoteFileName': b('cũ')}, seen = <String>[];
    final client = MockClient((r) async {
      expect(r.headers['authorization'], startsWith('AWS4-HMAC-SHA256 Credential=AK/'));
      seen.add(r.method);
      final path = r.url.path, old = files[path];
      switch (r.method) {
        case 'PUT':
          files[path] = r.bodyBytes;
        case 'DELETE':
          files.remove(path);
          return http.Response('', 204);
        default:
          if (old == null) return http.Response('NoSuchKey', 404);
          return http.Response.bytes(old, 200, headers: {'etag': '"1"'});
      }
      return http.Response('', 200);
    });
    S3Store open(String name) =>
        S3Store(endpoint: 'https://s3.vidu.vn', region: 'x', bucket: 'kho', accessKey: 'AK', secretKey: 'SK', prefix: '2fa', fileName: name, client: client);
    expect(await probeStore(open), isTrue);
    expect(seen, ['GET', 'PUT', 'GET', 'DELETE']);
    expect(files.map((k, v) => MapEntry(k, utf8.decode(v))), {'/kho/2fa/$remoteFileName': 'cũ'});
  });
}
