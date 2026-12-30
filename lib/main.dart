import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/app.dart';
import 'src/data/settings.dart';
import 'src/data/vault.dart';
import 'src/platform/device.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Be Vietnam Pro'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final device = RealDevice();
  final dir = await device.filesDir();
  await dir.create(recursive: true);
  final settings = await Settings.load(dir);
  final vault = Vault(device, dir);
  runApp(AuthenticatorApp(device: device, vault: vault, settings: settings, links: AuthenticatorApp.systemLinks()));
  await vault.init();
}
