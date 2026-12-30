import 'dart:io';

import 'package:relay/relay.dart';

Future<void> main() async {
  final env = Platform.environment;
  final storage = await Directory(env['DATA_DIR'] ?? 'data').create(recursive: true);
  final server = RelayServer(storage: storage, trustProxy: env['TRUST_PROXY'] == '1');
  await server.start(InternetAddress.anyIPv4, int.parse(env['PORT'] ?? '8080'));
  stdout.writeln('HiTechCloud 2FA relay: cổng ${server.port}, dữ liệu ở ${storage.path}');
}
