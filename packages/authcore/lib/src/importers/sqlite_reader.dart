import 'dart:convert';
import 'dart:typed_data';

import '../messages.dart';

/// Bộ đọc SQLite tối giản, chỉ đọc: duyệt toàn bộ một bảng thường. Đủ để nhập dữ liệu từ ứng dụng
/// khác mà không phải kèm thư viện gốc cho từng hệ điều hành.
class SqliteReader {
  SqliteReader(this._b) : _d = ByteData.sublistView(_b) {
    final size = _d.getUint16(16);
    _page = size == 1 ? 65536 : size;
    if (_page < 512) throw FormatException(tr('Cơ sở dữ liệu bị hỏng', 'The database is corrupted'));
    _usable = _page - _b[20];
    if (_d.getUint32(56) > 1) throw FormatException(tr('Cơ sở dữ liệu dùng bảng mã chưa hỗ trợ', 'The database uses an unsupported text encoding'));
  }

  final Uint8List _b;
  final ByteData _d;
  late final int _page, _usable;

  /// Mọi dòng của bảng [name], hoặc null nếu không có bảng đó.
  List<Map<String, Object?>>? table(String name) {
    try {
      for (final (_, m) in _scan(1, 0)) {
        if (m[0] != 'table' || '${m[1]}'.toLowerCase() != name.toLowerCase()) continue;
        final columns = _columns('${m[4]}');
        return [
          for (final (rowId, values) in _scan(m[3] as int, 0))
            {
              for (var i = 0; i < columns.length; i++)
                // Cột INTEGER PRIMARY KEY được lưu là NULL, giá trị thật nằm ở rowid.
                columns[i].$1: i < values.length ? (columns[i].$2 ? rowId : values[i]) : null,
            }
        ];
      }
      return null;
    } on RangeError {
      throw FormatException(tr('Cơ sở dữ liệu bị hỏng hoặc bị cắt cụt', 'The database is corrupted or truncated'));
    }
  }

  /// Tên cột lấy từ câu lệnh CREATE TABLE.
  static List<(String, bool)> _columns(String sql) {
    final body = sql.substring(sql.indexOf('(') + 1, sql.lastIndexOf(')'));
    final parts = <String>[];
    var depth = 0, start = 0;
    for (var i = 0; i < body.length; i++) {
      final ch = body[i];
      if (ch == '(') depth++;
      if (ch == ')') depth--;
      if (ch == ',' && depth == 0) {
        parts.add(body.substring(start, i));
        start = i + 1;
      }
    }
    parts.add(body.substring(start));
    final constraint = RegExp(r'^(primary|unique|check|foreign|constraint)\b', caseSensitive: false);
    return [
      for (final p in parts.map((p) => p.trim()))
        if (p.isNotEmpty && !constraint.hasMatch(p))
          (
            RegExp(r'^["`\[]?([^"`\]\s]+)').firstMatch(p)![1]!.toLowerCase(),
            RegExp(r'\binteger\s+primary\s+key\b', caseSensitive: false).hasMatch(p),
          ),
    ];
  }

  /// [seen] là các trang đã đọc: trang trỏ vòng về nhau thì đọc mãi không hết.
  Iterable<(int, List<Object?>)> _scan(int number, int depth, [Set<int>? visited]) sync* {
    final seen = visited ?? {};
    if (depth > 20 || !seen.add(number)) throw FormatException(tr('Cơ sở dữ liệu bị hỏng', 'The database is corrupted'));
    final base = (number - 1) * _page;
    final h = number == 1 ? base + 100 : base;
    final kind = _b[h], count = _d.getUint16(h + 3);
    if (kind == 5) {
      for (var i = 0; i < count; i++) {
        yield* _scan(_d.getUint32(base + _d.getUint16(h + 12 + i * 2)), depth + 1, seen);
      }
      yield* _scan(_d.getUint32(h + 8), depth + 1, seen);
    } else if (kind == 13) {
      for (var i = 0; i < count; i++) {
        final p = base + _d.getUint16(h + 8 + i * 2);
        final (size, p1) = _varint(_b, p);
        final (rowId, p2) = _varint(_b, p1);
        yield (rowId, _record(_payload(p2, size)));
      }
    } else {
      throw FormatException(tr('Cơ sở dữ liệu bị hỏng', 'The database is corrupted'));
    }
  }

  /// Ghép phần dữ liệu tràn sang các trang khác.
  Uint8List _payload(int pos, int size) {
    if (size < 0 || size > _b.length) throw FormatException(tr('Cơ sở dữ liệu bị hỏng', 'The database is corrupted'));
    final maxLocal = _usable - 35;
    if (size <= maxLocal) return Uint8List.sublistView(_b, pos, pos + size);
    final minLocal = (_usable - 12) * 32 ~/ 255 - 23;
    final k = minLocal + (size - minLocal) % (_usable - 4);
    final local = k <= maxLocal ? k : minLocal;
    final out = BytesBuilder()..add(Uint8List.sublistView(_b, pos, pos + local));
    var next = _d.getUint32(pos + local);
    while (out.length < size && next != 0) {
      final at = (next - 1) * _page;
      final left = size - out.length;
      out.add(Uint8List.sublistView(_b, at + 4, at + 4 + (left < _usable - 4 ? left : _usable - 4)));
      next = _d.getUint32(at);
    }
    return out.toBytes();
  }

  static List<Object?> _record(Uint8List p) {
    final d = ByteData.sublistView(p);
    var (end, at) = _varint(p, 0);
    var pos = end;
    final out = <Object?>[];
    while (at < end) {
      final (type, next) = _varint(p, at);
      at = next;
      final size = switch (type) {
        0 || 8 || 9 => 0,
        5 => 6,
        6 || 7 => 8,
        < 5 => type,
        _ => (type - 12) ~/ 2,
      };
      if (type >= 12) {
        final raw = Uint8List.sublistView(p, pos, pos + size);
        out.add(type.isEven ? raw : utf8.decode(raw, allowMalformed: true));
      } else if (type == 7) {
        out.add(d.getFloat64(pos));
      } else if (type == 0) {
        out.add(null);
      } else if (type >= 8) {
        out.add(type - 8);
      } else {
        var v = d.getInt8(pos);
        for (var i = 1; i < size; i++) {
          v = v * 256 + p[pos + i];
        }
        out.add(v);
      }
      pos += size;
    }
    return out;
  }

  static (int, int) _varint(Uint8List b, int pos) {
    var v = 0;
    for (var i = 0; i < 8; i++) {
      final x = b[pos + i];
      v = (v << 7) | (x & 0x7F);
      if (x < 0x80) return (v, pos + i + 1);
    }
    return ((v << 8) | b[pos + 8], pos + 9);
  }
}
