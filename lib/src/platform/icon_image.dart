import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:image/image.dart' as img;

const _prefix = 'png:', _side = 96;

/// Thu ảnh người dùng chọn thành biểu tượng vuông nhỏ, cất thẳng trong tài khoản nên đồng bộ và sao lưu cùng.
/// Null khi không đọc được ảnh. Bản cũ của ứng dụng gặp biểu tượng này thì hiện chữ cái đầu.
Future<String?> makeIcon(Uint8List bytes) => Isolate.run(() {
      try {
        final source = img.decodeImage(bytes);
        if (source == null) return null;
        final straight = img.bakeOrientation(source), side = min(straight.width, straight.height);
        final small = img.copyResizeCropSquare(straight, size: min(side, _side), interpolation: img.Interpolation.average);
        return '$_prefix${base64.encode(img.encodePng(small, level: 9))}';
      } on Exception {
        return null;
      }
    });

final _decoded = <String, Uint8List?>{};

/// Ảnh trong tên biểu tượng [icon], null khi đó không phải ảnh. Nhớ lại vì danh sách vẽ nhiều lần.
Uint8List? iconBytes(String? icon) {
  if (icon == null || !icon.startsWith(_prefix) || icon.length > 400000) return null;
  if (_decoded.length > 300) _decoded.clear();
  return _decoded.putIfAbsent(icon, () {
    try {
      final png = base64.decode(icon.substring(_prefix.length));
      // Tài khoản do người khác gửi có thể mang ảnh khổng lồ, nên đọc cỡ ở đầu tệp trước khi vẽ.
      // Chỉ nhận đúng PNG: loại khác không để cỡ ở chỗ này.
      const head = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52];
      if (!listEquals(png.sublist(0, 16), head)) return null;
      final size = ByteData.sublistView(png, 16, 24);
      return max(size.getUint32(0), size.getUint32(4)) <= 512 ? png : null;
    } on Exception {
      return null;
    } on RangeError {
      return null;
    }
  });
}
