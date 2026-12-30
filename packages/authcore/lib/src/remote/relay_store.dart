import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../account.dart';
import '../base32.dart';
import '../envelope.dart';
import 'remote_store.dart';

/// Kho đồng bộ trên máy chủ chuyển tiếp (`packages/relay`). Không cần tài khoản: ai có mã nhóm và mật
/// mã nhóm thì đọc ghi được.
///
/// Ngoài lớp mã hoá bằng mật khẩu sao lưu, tệp còn bọc thêm một lớp bằng khoá nhóm ngẫu nhiên 256 bit
/// chỉ các máy trong nhóm có. Nhờ vậy máy chủ hay người nghe lén không dò mật khẩu sao lưu được.
class RelayStore implements RemoteStore {
  RelayStore({required String url, required String id, required this.secret, required String key, http.Client? client})
      : _file = Uri.parse('${url.replaceFirst(RegExp(r'/+$'), '')}/v1/sync/$id'),
        _key = base64.decode(key),
        _client = client ?? http.Client();

  final Uri _file;
  final String secret;
  final Uint8List _key;
  final http.Client _client;

  List<int> get _aad => utf8.encode('htc2fa-group-1|${_file.pathSegments.last}');
  Map<String, String> get _auth => {'authorization': 'Bearer $secret'};

  /// Cấu hình của một nhóm mới trên máy chủ [url].
  static Map<String, Object?> newGroup(String url) =>
      {'provider': 'relay', 'url': url, 'id': newId(), 'secret': hexEncode(randomBytes(32)), 'key': base64.encode(randomBytes(32))};

  @override
  Future<RemoteBlob?> read() async {
    final r = await send(_client, bodyRequest('GET', _file, _auth), accept: {404});
    return r.statusCode == 404 ? null : RemoteBlob(await unseal(_key, r.bodyBytes, aad: _aad), revision: r.headers['etag']);
  }

  @override
  Future<void> write(Uint8List bytes, {RemoteBlob? previous}) async {
    await send(
        _client,
        bodyRequest('PUT', _file, {
          ..._auth,
          'content-type': 'application/octet-stream',
          if (previous == null) 'if-none-match': '*' else 'if-match': previous.revision!,
        }, await seal(_key, bytes, aad: _aad)));
  }

  /// Chờ tới khi bản trên máy chủ khác [revision]. Trả về false nếu hết lượt chờ mà chưa có gì mới.
  Future<bool> changed(String revision) async {
    final r = await send(
        _client, bodyRequest('GET', _file.replace(query: 'wait=25'), {..._auth, 'if-none-match': revision}),
        accept: {304});
    return r.statusCode != 304;
  }

  void close() => _client.close();
}
