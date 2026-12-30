import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../messages.dart';

/// Đủ dùng để đọc các tệp ZIP mà trình quản lý mật khẩu xuất ra (1Password `.1pux`, Dashlane, Proton Pass, WinAuth) và
/// để ghi một tệp ZIP không nén. Không hỗ trợ ZIP64 và ZIP có mật khẩu.
const _maxUnzipped = 64 << 20, _maxFiles = 5000;

bool looksLikeZip(Uint8List b) => b.length >= 22 && b[0] == 0x50 && b[1] == 0x4B && (b[2] == 3 && b[3] == 4 || b[2] == 5 && b[3] == 6);

FormatException _broken() => FormatException(tr('Tệp ZIP bị hỏng', 'The ZIP file is corrupted'));

/// Tên và nội dung các tệp được [want] nhận.
Map<String, Uint8List> readZip(Uint8List b, {required bool Function(String name) want}) {
  final d = ByteData.sublistView(b), out = <String, Uint8List>{};
  int u16(int at) => at >= 0 && at + 2 <= b.length ? d.getUint16(at, Endian.little) : throw _broken();
  int u32(int at) => at >= 0 && at + 4 <= b.length ? d.getUint32(at, Endian.little) : throw _broken();
  Uint8List slice(int at, int length) => at >= 0 && at + length <= b.length ? Uint8List.sublistView(b, at, at + length) : throw _broken();
  // Mục lục nằm ở cuối, sau nó có thể còn lời ghi chú dài tới 64 KB.
  var end = b.length - 22;
  while (end >= 0 && end >= b.length - 22 - 0xFFFF && u32(end) != 0x06054b50) {
    end--;
  }
  if (end < 0 || u32(end) != 0x06054b50) throw _broken();
  final count = u16(end + 10);
  if (count > _maxFiles) throw _broken();
  var at = u32(end + 16), total = 0;
  for (var i = 0; i < count; i++) {
    if (u32(at) != 0x02014b50) throw _broken();
    final flags = u16(at + 8), method = u16(at + 10), packed = u32(at + 20), nameLength = u16(at + 28), local = u32(at + 42);
    final name = utf8.decode(slice(at + 46, nameLength), allowMalformed: true);
    at += 46 + nameLength + u16(at + 30) + u16(at + 32);
    if (name.endsWith('/') || !want(name)) continue;
    if (flags & 1 != 0) throw FormatException(tr('Tệp ZIP có mật khẩu. Hãy giải nén rồi chọn tệp bên trong', 'The ZIP file has a password. Unzip it, then choose the file inside'));
    if (u32(local) != 0x04034b50) throw _broken();
    final data = slice(local + 30 + u16(local + 26) + u16(local + 28), packed);
    final content = switch (method) {
      0 => data,
      8 => inflate(data, limit: _maxUnzipped - total),
      _ => throw _broken(),
    };
    if ((total += content.length) > _maxUnzipped) throw _broken();
    out[name] = content;
  }
  return out;
}

/// Giải nén có trần: tệp vài KB có thể bung ra hàng GB để làm treo máy.
Uint8List inflate(Uint8List data, {bool gzip = false, int limit = _maxUnzipped}) {
  final out = _Capped(limit);
  try {
    final sink = (gzip ? ZLibDecoder() : ZLibDecoder(raw: true)).startChunkedConversion(out);
    // Đưa vào từng khúc nhỏ để kịp dừng trước khi phần bung ra chiếm hết bộ nhớ.
    for (var i = 0; i < data.length; i += 4096) {
      sink.add(Uint8List.sublistView(data, i, min(i + 4096, data.length)));
    }
    sink.close();
  } on FormatException {
    throw out.over ? FormatException(tr('Tệp đòi quá nhiều tài nguyên để mở', 'The file needs too many resources to open')) : _broken();
  }
  return out.bytes.takeBytes();
}

class _Capped implements Sink<List<int>> {
  _Capped(this.limit);
  final int limit;
  final bytes = BytesBuilder(copy: false);
  bool over = false;

  @override
  void add(List<int> data) {
    bytes.add(data);
    if (bytes.length <= limit) return;
    over = true;
    throw const FormatException();
  }

  @override
  void close() {}
}

/// Gói các tệp thành ZIP, không nén vì ảnh PNG đã nén sẵn.
Uint8List writeZip(Map<String, Uint8List> files) {
  final out = BytesBuilder(), index = BytesBuilder();
  Uint8List pack(List<(int, int)> fields) {
    final b = BytesBuilder();
    for (final (size, value) in fields) {
      for (var i = 0; i < size; i++) {
        b.addByte((value >> (8 * i)) & 0xFF);
      }
    }
    return b.takeBytes();
  }

  for (final MapEntry(key: name, value: data) in files.entries) {
    final n = utf8.encode(name), at = out.length;
    // Cờ 0x800: tên tệp là UTF-8. Ngày giờ để cố định 1/1/1980, không để lộ lúc xuất.
    final common = [(2, 20), (2, 0x800), (2, 0), (2, 0), (2, 0x21), (4, _crc32(data)), (4, data.length), (4, data.length), (2, n.length), (2, 0)];
    out
      ..add(pack([(4, 0x04034b50), ...common]))
      ..add(n)
      ..add(data);
    index
      ..add(pack([(4, 0x02014b50), (2, 20), ...common, (2, 0), (2, 0), (2, 0), (4, 0), (4, at)]))
      ..add(n);
  }
  final start = out.length, list = index.takeBytes();
  out
    ..add(list)
    ..add(pack([(4, 0x06054b50), (4, 0), (2, files.length), (2, files.length), (4, list.length), (4, start), (2, 0)]));
  return out.takeBytes();
}

int _crc32(Uint8List data) {
  var c = 0xFFFFFFFF;
  for (final b in data) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

final _crcTable = [
  for (var n = 0; n < 256; n++) Iterable<int>.generate(8).fold(n, (c, _) => c.isOdd ? 0xEDB88320 ^ (c >> 1) : c >> 1),
];
