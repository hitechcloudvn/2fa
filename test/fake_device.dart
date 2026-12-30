import 'dart:io';
import 'dart:typed_data';

import 'package:hitechcloud_2fa/src/platform/device.dart';

/// Thiết bị giả: kho khoá nằm trong bộ nhớ, hộp chọn tệp trả về thứ kiểm thử đặt sẵn.
class FakeDevice implements Device {
  FakeDevice(this.dir);
  final Directory dir;
  StoredKey? key;
  bool keystoreWorks = true, authResult = true, canAuth = true;
  int authCalls = 0;
  Uint8List? nextFile;
  String? nextFolder;
  final saved = <String, Uint8List>{};

  @override
  Future<Directory> filesDir() async => dir;
  @override
  Future<StoredKey?> readKey() async => keystoreWorks ? key : throw Exception('không có kho khoá');
  @override
  Future<void> writeKey(StoredKey k) async => keystoreWorks ? key = k : throw Exception('không có kho khoá');
  @override
  Future<void> deleteKey() async => key = null;
  @override
  Future<bool> canAuthenticate() async => canAuth;
  @override
  Future<bool> authenticate(String reason) async {
    authCalls++;
    return authResult;
  }

  @override
  Future<Uint8List?> pickFile({bool image = false}) async => nextFile;
  @override
  Future<bool> saveFile(String name, Uint8List bytes) async {
    saved[name] = bytes;
    return true;
  }

  @override
  Future<String?> pickFolder() async => nextFolder;
  @override
  Future<void> openUrl(String url) async {}
}
