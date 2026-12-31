import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/src/platform/store.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.dir);
  final String dir;
  @override
  Future<String?> getApplicationSupportPath() async => dir;
}

void main() {
  late Directory temp, old;
  final real = PathProviderPlatform.instance;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('store');
    old = await Directory(p.join(temp.path, 'Roaming')).create();
    PathProviderPlatform.instance = _Paths(old.path);
  });
  tearDown(() async {
    isStore = false;
    PathProviderPlatform.instance = real;
    await temp.delete(recursive: true);
  });
  Future<Directory> open() async {
    PathProviderPlatform.instance = _Paths(old.path);
    await useStore('HTC.2FA_abc', localAppData: temp.path);
    return getApplicationSupportDirectory();
  }

  test('bản Store chép kho cũ đúng một lần, rồi hai bản không đụng tệp của nhau', () async {
    await File(p.join(old.path, 'vault.json')).writeAsString('cũ');
    await File(p.join(old.path, 'instance.lock')).writeAsString('');
    await File(p.join((await Directory(p.join(old.path, 'con')).create()).path, 'a')).writeAsString('a');
    final dir = await open();
    expect(isStore, isTrue);
    expect(p.isWithin(p.join(temp.path, 'Packages', 'HTC.2FA_abc', 'LocalState'), dir.path), isTrue);
    expect(await File(p.join(dir.path, 'vault.json')).readAsString(), 'cũ');
    expect(await File(p.join(dir.path, 'con', 'a')).readAsString(), 'a');
    expect(File(p.join(dir.path, 'instance.lock')).existsSync(), isFalse);

    await File(p.join(dir.path, 'vault.json')).writeAsString('mới');
    expect(await File(p.join(old.path, 'vault.json')).readAsString(), 'cũ');
    expect(await File(p.join((await open()).path, 'vault.json')).readAsString(), 'mới');
  });

  test('chép dở thì lần sau chép lại từ đầu', () async {
    await File(p.join(old.path, 'vault.json')).writeAsString('đủ');
    final part = await Directory(p.join(temp.path, 'Packages', 'HTC.2FA_abc', 'LocalState', 'Kho.tam')).create(recursive: true);
    await File(p.join(part.path, 'rác')).writeAsString('');
    final dir = await open();
    expect(await File(p.join(dir.path, 'vault.json')).readAsString(), 'đủ');
    expect(File(p.join(dir.path, 'rác')).existsSync(), isFalse);
  });

  test('bản cài thường giữ nguyên thư mục', () async {
    await useStore('', localAppData: temp.path);
    expect(isStore, isFalse);
    expect((await getApplicationSupportDirectory()).path, old.path);
  });

  test('tiện ích trình duyệt chỉ được làm mới khi đã từng chép ra', () async {
    final files = await open();
    final bundled = await Directory(p.join(temp.path, 'goi')).create();
    final manifest = File(p.join(bundled.path, 'manifest.json'));
    await manifest.writeAsString('1');
    final dir = await storeExtension(bundled, files, always: false);
    expect(dir.existsSync(), isFalse);
    await storeExtension(bundled, files);
    await manifest.writeAsString('2');
    await storeExtension(bundled, files, always: false);
    expect(await File(p.join(dir.path, 'manifest.json')).readAsString(), '2');
  });
}
