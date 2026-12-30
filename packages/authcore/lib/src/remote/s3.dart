import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../messages.dart';
import 'remote_store.dart';

/// Lưu trữ đối tượng tương thích S3: HiTechCloud Object Storage, MinIO, AWS, Cloudflare R2...
class S3Store implements ProbeStore {
  S3Store({
    required String endpoint,
    required this.region,
    required this.bucket,
    required this.accessKey,
    required this.secretKey,
    this.prefix = '',
    this.fileName = remoteFileName,
    http.Client? client,
    DateTime Function()? clock,
  })  : _endpoint = Uri.parse(endpoint),
        _client = client ?? http.Client(),
        _clock = clock ?? DateTime.now;

  final Uri _endpoint;
  final String region, bucket, accessKey, secretKey, prefix, fileName;
  final http.Client _client;
  final DateTime Function() _clock;

  Uri get _url => _endpoint.replace(pathSegments: [
        ..._endpoint.pathSegments.where((s) => s.isNotEmpty),
        bucket,
        ...prefix.split('/').where((s) => s.isNotEmpty),
        fileName,
      ]);

  @override
  Future<RemoteBlob?> read() async {
    final r = await send(_client, _signed('GET', const []), accept: {404});
    if (r.statusCode == 404) {
      // Thiếu tệp là bình thường ở lần đầu, thiếu bucket thì phải báo.
      if (r.body.contains('NoSuchBucket')) throw RemoteException(tr('Không có bucket "{0}"', 'There is no bucket "{0}"', [bucket]), status: 404);
      return null;
    }
    return RemoteBlob(r.bodyBytes, revision: r.headers['etag']);
  }

  @override
  Future<void> write(Uint8List bytes, {RemoteBlob? previous}) async {
    final r = await send(
        _client,
        _signed('PUT', bytes, {
          if (previous == null) 'if-none-match': '*',
          if (previous?.revision != null) 'if-match': previous!.revision!,
        }),
        accept: {501});
    // Một số máy chủ S3 cũ chưa hỗ trợ ghi kèm điều kiện.
    if (r.statusCode == 501) await send(_client, _signed('PUT', bytes));
  }

  @override
  Future<void> delete() => send(_client, _signed('DELETE', const []), accept: {404});

  http.Request _signed(String method, List<int> body, [Map<String, String> extra = const {}]) {
    final url = _url;
    return bodyRequest(method, url, signV4(method, url, body, extra), method == 'PUT' ? body : null);
  }

  /// Ký theo AWS Signature V4.
  Map<String, String> signV4(String method, Uri url, List<int> body, Map<String, String> extra) {
    final stamp =
        '${_clock().toUtc().toIso8601String().replaceAll(RegExp(r'[-:]|\.\d+'), '').replaceAll('Z', '')}Z';
    final day = stamp.substring(0, 8);
    final hash = sha256.convert(body).toString();
    final headers = {
      ...extra,
      'host': url.hasPort ? '${url.host}:${url.port}' : url.host,
      'x-amz-content-sha256': hash,
      'x-amz-date': stamp,
    };
    final names = headers.keys.toList()..sort();
    final signedNames = names.join(';');
    final canonical = [
      method,
      '/${url.pathSegments.map(_encode).join('/')}',
      '',
      ...names.map((n) => '$n:${headers[n]!.trim()}'),
      '',
      signedNames,
      hash,
    ].join('\n');
    final scope = '$day/$region/s3/aws4_request';
    final toSign = ['AWS4-HMAC-SHA256', stamp, scope, sha256.convert(utf8.encode(canonical))].join('\n');
    List<int> mac(List<int> key, String text) => Hmac(sha256, key).convert(utf8.encode(text)).bytes;
    final key = mac(mac(mac(mac(utf8.encode('AWS4$secretKey'), day), region), 's3'), 'aws4_request');
    return {
      ...headers..remove('host'),
      'authorization': 'AWS4-HMAC-SHA256 Credential=$accessKey/$scope, '
          'SignedHeaders=$signedNames, Signature=${Hmac(sha256, key).convert(utf8.encode(toSign))}',
    };
  }

  static String _encode(String s) => Uri.encodeComponent(s).replaceAllMapped(
      RegExp(r"[!'()*]"), (m) => '%${m[0]!.codeUnitAt(0).toRadixString(16).toUpperCase()}');
}
