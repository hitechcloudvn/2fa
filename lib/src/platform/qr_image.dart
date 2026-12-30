import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

/// Tìm mã QR trong một ảnh. Trả về null nếu không thấy.
Future<String?> decodeQrImage(Uint8List bytes) => Isolate.run(() {
      final img.Image? source;
      try {
        source = img.decodeImage(bytes);
      } on Object {
        return null;
      }
      if (source == null) return null;
      // Ảnh chụp lớn thường đọc được khi thu nhỏ; mã nhỏ trong ảnh chụp màn hình thì cần giữ nguyên cỡ.
      final longest = max(source.width, source.height);
      for (final size in {if (longest > 900) 800, if (longest > 1800) 1600, longest}) {
        final im = size == longest
            ? source
            : img.copyResize(source,
                width: source.width >= source.height ? size : null,
                height: source.width >= source.height ? null : size,
                interpolation: img.Interpolation.average);
        final text = _decode(im);
        if (text != null) return text;
      }
      return null;
    });

String? _decode(img.Image im) {
  final pixels = Int32List(im.width * im.height);
  var i = 0;
  for (final p in im) {
    // Nền trong suốt coi như trắng.
    final a = p.maxChannelValue == 0 ? 1.0 : p.aNormalized;
    int ch(num v) => (255 * (1 - a) + 255 * v * a).round();
    pixels[i++] = 0xFF << 24 | ch(p.rNormalized) << 16 | ch(p.gNormalized) << 8 | ch(p.bNormalized);
  }
  final source = RGBLuminanceSource(im.width, im.height, pixels);
  for (final s in [source, source.invert()]) {
    for (final b in [HybridBinarizer(s), GlobalHistogramBinarizer(s)]) {
      try {
        return QRCodeReader()
            .decode(BinaryBitmap(b), hints: DecodeHints()..put(DecodeHintType.tryHarder))
            .text;
      } on Object {
        // Mã bị che một phần làm thư viện ném cả ArgumentError, không chỉ Exception.
        continue;
      }
    }
  }
  return null;
}
