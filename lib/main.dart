import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'src/app.dart';
import 'src/data/backup.dart';
import 'src/data/settings.dart';
import 'src/data/vault.dart';
import 'src/platform/bridge.dart';
import 'src/platform/device.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Be Vietnam Pro'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final device = RealDevice();
  final dir = await device.filesDir();
  await dir.create(recursive: true);
  final settings = await Settings.load(dir);
  if (isDesktop && !await _claim(dir)) {
    runApp(AlreadyRunningApp(settings: settings));
    return;
  }
  if (Platform.isIOS) {
    await BackupService.showIn(Directory(p.join((await getApplicationDocumentsDirectory()).path, 'Backups')), dir);
  }
  final vault = Vault(device, dir);
  runApp(AuthenticatorApp(device: device, vault: vault, settings: settings, links: AuthenticatorApp.systemLinks(args)));
  await vault.init();
}

/// Giữ khoá tới khi tiến trình kết thúc: hai cửa sổ cùng ghi một kho sẽ đè mất thay đổi của nhau.
RandomAccessFile? _instanceLock;

Future<bool> _claim(Directory dir) async {
  try {
    _instanceLock = await File(p.join(dir.path, 'instance.lock')).open(mode: FileMode.write);
    await _instanceLock!.lock();
    return true;
  } on FileSystemException {
    return false;
  }
}
