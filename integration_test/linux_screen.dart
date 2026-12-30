import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hitechcloud_2fa/src/platform/bridge.dart';
import 'package:hitechcloud_2fa/src/platform/qr_image.dart';

/// Chỉ để tool/thu-khay-linux.py thử hàm chụp màn hình trên máy thật.
void main() {
  runApp(const ColoredBox(color: Colors.white));
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    await Future<void>.delayed(const Duration(seconds: 1));
    String text;
    try {
      final b = await Bridge.captureScreen();
      text = b == null ? 'rỗng' : await decodeQrImage(b) ?? 'không có mã';
      await Bridge.copySecret('123456', 30);
      text += ' ${(await Clipboard.getData('text/plain'))?.text}';
    } on Object catch (e) {
      text = '$e';
    }
    File(Platform.environment['KET_QUA']!).writeAsStringSync(text);
  });
}
