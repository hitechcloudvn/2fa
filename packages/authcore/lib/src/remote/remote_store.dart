import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../account.dart';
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

/// Nơi lưu thử được bằng một tệp nháp, xem [probeStore].
abstract interface class ProbeStore implements RemoteStore {
  Future<void> delete();
}

/// Thử ghi, đọc lại rồi xoá một tệp nhỏ tên lạ, không đụng tới tệp đồng bộ. Trả về true nếu ở đó đã có dữ liệu đồng bộ.
Future<bool> probeStore(ProbeStore Function(String fileName) open) async {
  final bytes = randomBytes(32), draft = open('hitechcloud-2fa-${newId().substring(0, 8)}.tmp');
  final exists = await open(remoteFileName).read() != null;
  await draft.write(bytes);
  try {
    final back = await draft.read();
    if (back == null || base64.encode(back.bytes) != base64.encode(bytes)) {
      throw RemoteException(tr('Máy chủ nhận tệp nhưng trả lại nội dung khác', 'The server took the file but returned different content'));
    }
  } finally {
    // Không xoá được thì còn lại một tệp 32 byte vô hại, không đáng báo là hỏng.
    await draft.delete().catchError((Object _) {});
  }
  return exists;
}

const requestTimeout = Duration(seconds: 30);

/// Trần cho cả lượt tải và cho cỡ nội dung. Tệp đồng bộ chỉ vài trăm KB, nên máy chủ gửi nhiều hơn
/// hoặc nhỏ giọt mãi không xong là bất thường.
const transferTimeout = Duration(minutes: 2);
const maxBody = 16 << 20;

Future<http.Response> _receive(http.StreamedResponse r, Duration limit) async {
  final clock = Stopwatch()..start();
  final body = BytesBuilder(copy: false);
  await for (final chunk in r.stream.timeout(requestTimeout)) {
    body.add(chunk);
    if (clock.elapsed > limit) throw TimeoutException(null, limit);
    if (body.length > maxBody) throw RemoteException(tr('Máy chủ gửi về quá nhiều dữ liệu', 'The server sent too much data'));
  }
  return http.Response.bytes(body.takeBytes(), r.statusCode, headers: r.headers, request: r.request);
}

/// Máy trong mạng nội bộ, nơi dùng HTTP thường tạm chấp nhận được. So khớp cả tên hoặc cả địa chỉ:
/// `10.vidu.com` là tên miền ngoài Internet chứ không phải địa chỉ 10.x.
bool isPrivateHost(String host) {
  final h = host.toLowerCase();
  if (h == 'localhost' || h == '::1' || RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)*\.(local|lan)$').hasMatch(h)) return true;
  final m = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(h);
  if (m == null) return false;
  final [a, b, c, d] = [for (var i = 1; i <= 4; i++) int.parse(m[i]!)];
  if (a > 255 || b > 255 || c > 255 || d > 255) return false;
  // 100.64.0.0/10: mạng riêng ảo kiểu Tailscale.
  return a == 127 || a == 10 || (a == 100 && b >= 64 && b <= 127) || (a == 192 && b == 168) || (a == 172 && b >= 16 && b <= 31);
}

/// Gửi yêu cầu và quy lỗi về một kiểu chung.
Future<http.Response> send(http.Client client, http.BaseRequest request,
    {Set<int> accept = const {}, Duration limit = transferTimeout}) async {
  final http.Response r;
  try {
    r = await _receive(await client.send(request).timeout(requestTimeout), limit);
  } on RemoteException {
    rethrow;
  } on Exception catch (e) {
    throw RemoteException(tr('Không kết nối được tới {0}: {1}', 'Could not connect to {0}: {1}', [request.url.host, e]));
  }
  if ((r.statusCode >= 200 && r.statusCode < 300) || accept.contains(r.statusCode)) return r;
  if (r.statusCode == 409 || r.statusCode == 412) throw RemoteConflict();
  throw RemoteException(
      switch (r.statusCode) {
        401 || 403 => tr('Máy chủ từ chối đăng nhập ({0})', 'The server refused the sign-in ({0})', [r.statusCode]),
        404 => tr('Không tìm thấy đường dẫn trên máy chủ (404)', 'Path not found on the server (404)'),
        507 => tr('Dung lượng lưu trữ đã đầy (507)', 'The storage is full (507)'),
        _ => tr('Máy chủ {0} trả lỗi {1}', '{0} returned error {1}', [request.url.host, r.statusCode]),
      },
      status: r.statusCode);
}

http.Request bodyRequest(String method, Uri url, Map<String, String> headers, [List<int>? body]) {
  final r = http.Request(method, url)..headers.addAll(headers);
  if (body != null) r.bodyBytes = body;
  return r;
}
