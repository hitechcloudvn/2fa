import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../messages.dart';

const remoteFileName = 'hitechcloud-2fa.htc2fa';

class RemoteBlob {
  RemoteBlob(this.bytes, {this.revision, this.fileId});
  final Uint8List bytes;

  /// Phiên bản trên máy chủ, dùng để phát hiện máy khác vừa ghi đè.
  final String? revision;
  final String? fileId;
}

/// Tệp trên máy chủ đã đổi kể từ lần đọc gần nhất.
class RemoteConflict implements Exception {
  @override
  String toString() => tr('Một thiết bị khác vừa đồng bộ, hãy thử lại', 'Another device has just synced, please try again');
}

class RemoteException implements Exception {
  RemoteException(this.message, {this.status});
  final String message;
  final int? status;

  /// Đăng nhập hết hạn hoặc sai thông tin.
  bool get isAuth => status == 401 || status == 403;

  @override
  String toString() => message;
}

/// Nơi lưu một tệp đồng bộ đã mã hoá.
abstract interface class RemoteStore {
  /// Trả về null nếu chưa có tệp.
  Future<RemoteBlob?> read();

  /// Ghi tệp. [previous] là kết quả [read] ngay trước đó; ném [RemoteConflict] nếu đã bị ghi xen.
  Future<void> write(Uint8List bytes, {RemoteBlob? previous});
}

const requestTimeout = Duration(seconds: 30);

/// Gửi yêu cầu và quy lỗi về một kiểu chung.
Future<http.Response> send(http.Client client, http.BaseRequest request,
    {Set<int> accept = const {}}) async {
  final http.Response r;
  try {
    r = await http.Response.fromStream(await client.send(request).timeout(requestTimeout));
  } on RemoteException {
    rethrow;
  } on Exception catch (e) {
    throw RemoteException(tr('Không kết nối được tới ${request.url.host}: $e', 'Could not connect to ${request.url.host}: $e'));
  }
  if ((r.statusCode >= 200 && r.statusCode < 300) || accept.contains(r.statusCode)) return r;
  if (r.statusCode == 409 || r.statusCode == 412) throw RemoteConflict();
  throw RemoteException(
      switch (r.statusCode) {
        401 || 403 => tr('Máy chủ từ chối đăng nhập (${r.statusCode})', 'The server refused the sign-in (${r.statusCode})'),
        404 => tr('Không tìm thấy đường dẫn trên máy chủ (404)', 'Path not found on the server (404)'),
        507 => tr('Dung lượng lưu trữ đã đầy (507)', 'The storage is full (507)'),
        _ => tr('Máy chủ ${request.url.host} trả lỗi ${r.statusCode}', '${request.url.host} returned error ${r.statusCode}'),
      },
      status: r.statusCode);
}

http.Request bodyRequest(String method, Uri url, Map<String, String> headers, [List<int>? body]) {
  final r = http.Request(method, url)..headers.addAll(headers);
  if (body != null) r.bodyBytes = body;
  return r;
}
