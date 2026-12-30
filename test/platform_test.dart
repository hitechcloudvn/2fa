import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/l10n/app_localizations.dart';
import 'package:hitechcloud_2fa/src/platform/linux_autostart.dart';
import 'package:hitechcloud_2fa/src/ui/app_icon_tile.dart';
import 'package:hitechcloud_2fa/src/ui/theme.dart';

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

  testWidgets('đổi biểu tượng: đánh dấu cái đang dùng, vừa màn hình 320 điểm với chữ 200%', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var now = 'jade';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('vn.hitechcloud.authenticator/platform'), (c) async {
      if (c.method == 'appIcon') return now;
      if (c.arguments == 'key') throw PlatformException(code: 'icon');
      now = c.arguments as String;
      return null;
    });
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: const Locale('vi'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(2)), child: Scaffold(body: SingleChildScrollView(child: AppIconTile()))),
    ));
    await tester.pumpAndSettle();
    bool chosen(String name) => tester.widget<Semantics>(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == name)).properties.selected!;
    expect([chosen('Trắng'), chosen('Ngọc bích')], [false, true]);
    await tester.tap(find.byTooltip('Đêm'));
    await tester.pumpAndSettle();
    expect([now, chosen('Đêm'), chosen('Ngọc bích')], ['night', true, false]);
    await tester.tap(find.byTooltip('Chìa khoá, không có logo'));
    await tester.pumpAndSettle();
    expect(find.text('Máy này không đổi được biểu tượng.'), findsOneWidget);
    expect(chosen('Đêm'), isTrue);
  });
}
