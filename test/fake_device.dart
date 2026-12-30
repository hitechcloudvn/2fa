import 'dart:io';
import 'dart:typed_data';

import 'package:hitechcloud_2fa/src/platform/device.dart';

/// Thiết bị giả: kho khoá nằm trong bộ nhớ, hộp chọn tệp trả về thứ kiểm thử đặt sẵn.
class FakeDevice implements Device {
  FakeDevice(this.dir);
  final Directory dir;
  Uint8List? key;
  bool deleteWorks = true;
  int reads = 0;
  bool keystoreWorks = true, authResult = true, canAuth = true;
  int authCalls = 0;
  Uint8List? nextFile;
  String? nextFolder;
  final opened = <String>[];
  final saved = <String, Uint8List>{};

  @override
  Future<Directory> filesDir() async => dir;
  @override
  Future<Uint8List?> readKey() async => ++reads > 0 && keystoreWorks ? key : throw Exception('không có kho khoá');
  @override
  Future<void> writeKey(Uint8List k) async => keystoreWorks ? key = k : throw Exception('không có kho khoá');
  @override
  Future<void> deleteKey({Uint8List? known}) async => deleteWorks ? key = null : throw Exception('không xoá được');
  @override
  Future<bool> canAuthenticate() async => canAuth;
  @override
  Future<bool> authenticate(String reason) async {
    authCalls++;
    return authResult;
  }

  @override
  Future<Uint8List?> pickFile({bool image = false}) async => nextFile;
  List<(String, Uint8List)>? nextFiles;
  @override
  Future<List<(String, Uint8List)>> pickFiles() async => nextFiles ?? [if (nextFile case final b?) ('', b)];
  List<Uint8List>? nextImages;
  @override
  Future<List<Uint8List>> pickImages() async => nextImages ?? [?nextFile];
  @override
  Future<bool> saveFile(String name, Uint8List bytes) async {
    saved[name] = bytes;
    return true;
  }

  @override
  Future<String?> pickFolder() async => nextFolder;
  @override
  Future<void> openUrl(String url) async => opened.add(url);
  @override
  Future<void> excludeFromBackup(File file) async {}
}
