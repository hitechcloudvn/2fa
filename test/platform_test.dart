import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/src/platform/linux_autostart.dart';

void main() {
  test('khởi động cùng máy trên Linux: ghi và xoá đúng tệp, báo khi không ghi được', () async {
    final home = Directory.systemTemp.createTempSync('htc2fa');
    addTearDown(() => home.deleteSync(recursive: true));
    final auto = LinuxAutostart(environment: {'HOME': home.path, 'XDG_CONFIG_HOME': 'tuong/doi'}, program: '/opt/Ứng dụng 100%/a"b');
    expect(auto.file.path, '${home.path}/.config/autostart/vn.hitechcloud.authenticator.desktop');
    expect(await auto.on, isFalse);
    expect(await auto.set(false), isTrue);
    expect(await auto.set(true), isTrue);
    expect(await auto.on, isTrue);
    expect(await auto.file.readAsString(), contains(r'Exec="/opt/Ứng dụng 100%%/a\\"b" --hidden'));
    expect(await auto.set(false), isTrue);
    expect(await auto.on, isFalse);

    final file = File('${home.path}/tep')..createSync();
    expect(await LinuxAutostart(environment: {'XDG_CONFIG_HOME': file.path}).set(true), isFalse);
  });
}
