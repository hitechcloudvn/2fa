import 'dart:async';
import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:bluetooth_low_energy/bluetooth_low_energy.dart' show BluetoothLowEnergyState;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/src/app.dart';
import 'package:hitechcloud_2fa/src/data/backup.dart';
import 'package:hitechcloud_2fa/src/data/paired.dart';
import 'package:hitechcloud_2fa/src/data/pairing.dart';
import 'package:hitechcloud_2fa/src/data/settings.dart';
import 'package:hitechcloud_2fa/src/data/vault.dart';
import 'package:hitechcloud_2fa/src/platform/bluetooth.dart';
import 'package:hitechcloud_2fa/src/platform/nfc.dart';
import 'package:hitechcloud_2fa/src/ui/account_menu.dart';
import 'package:hitechcloud_2fa/src/ui/common.dart';
import 'package:hitechcloud_2fa/src/ui/devices_page.dart';
import 'package:hitechcloud_2fa/src/ui/shares_page.dart';

import 'devices_test.dart' as devices show acc;
import 'fake_device.dart';
import 'fake_radio.dart';

/// Mã theo lượt, để thẻ ở trang chính không đổi hình theo đồng hồ.
Account acc(String issuer, int seed) => devices.acc(issuer, seed).copyWith(type: OtpType.hotp);

/// Vùng chạy theo giờ thật, lấy trước khi kiểm thử giao diện thay bằng giờ giả.
late Zone real;

/// Máy giả trên màn hình 320 px, chữ phóng 200 %: tràn khung là kiểm thử hỏng.
class Screen {
  Screen(this.t);
  final WidgetTester t;
  final links = StreamController<Uri>();
  late final Vault vault;
  late final Settings settings;

  Future<void> start() async {
    t.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.runAsync(() async {
      for (final (family, files) in [
        ('BeVietnamPro', ['assets/fonts/BeVietnamPro-Regular.ttf']),
      ]) {
        final f = FontLoader(family);
        for (final x in files) {
          f.addFont(File(x).readAsBytes().then(ByteData.sublistView));
        }
        await f.load();
      }
      final dir = Directory.systemTemp.createTempSync('htc2fa'), device = FakeDevice(dir);
      addTearDown(() => dir.deleteSync(recursive: true));
      settings = await Settings.load(dir)
        ..language = 'vi';
      vault = Vault(device, dir);
      await vault.init();
      await vault.create();
      await vault.add([acc('GitHub', 1)]);
      await t.pumpWidget(AuthenticatorApp(device: device, vault: vault, settings: settings, links: links.stream));
    });
    await step();
  }

  /// Việc thật (mã hoá, tệp, cổng mạng) chạy ngoài đồng hồ giả.
  Future<void> step([int ms = 60]) async {
    await t.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  /// Máy kia chạy theo giờ thật, còn màn hình máy này vẫn được vẽ tiếp trong lúc chờ.
  Future<T> other<T>(Future<T> Function() f) async {
    late T value;
    Object? error;
    var done = false;
    real.run(() => unawaited(f().then<void>((v) => value = v, onError: (Object e, StackTrace st) => error = '$e\n$st').whenComplete(() => done = true)));
    for (var i = 0; i < 150 && !done; i++) {
      await step();
    }
    if (error case final e?) fail('Máy kia lỗi: $e');
    if (!done) fail('Máy kia chờ mãi không xong');
    return value;
  }

  /// Khung cuộn của trang trên cùng, bỏ khung cuộn riêng bên trong ô chữ.
  Finder get _page => find.byElementPredicate((e) => e.widget is Scrollable && e.findAncestorWidgetOfExactType<EditableText>() == null).last;

  Future<void> see(Finder f) async {
    for (var i = 0; i < 80 && f.evaluate().isEmpty; i++) {
      await step();
    }
    expect(f, findsOneWidget, reason: [for (final x in t.widgetList<Text>(find.byType(Text))) x.data].join(' | '));
  }

  Future<void> tap(String text) async {
    final f = find.text(text);
    await scrollTo(f);
    await t.tap(f.last);
    await step();
  }

  Future<void> open(Widget page) async {
    unawaited(t.element(find.byType(Scaffold).first).push<void>(page));
    await step();
  }

  Future<void> scrollTo(Finder f) async {
    if (f.evaluate().isEmpty) {
      // Trang có thể đang cuộn dở ở cuối.
      t.state<ScrollableState>(_page).position.jumpTo(0);
      await t.pump();
    }
    if (f.evaluate().isEmpty) await t.scrollUntilVisible(f, 120, scrollable: _page);
    // Đưa vào giữa để không nằm dưới thanh tiêu đề.
    await Scrollable.ensureVisible(t.element(f.last), alignment: .5);
    await t.pump();
  }

  Future<void> stop() async {
    await t.pumpWidget(const SizedBox());
    await step(200);
    await t.pump(const Duration(minutes: 6));
  }
}

void main() {
  const near = MethodChannel('vn.hitechcloud.authenticator/near');
  late Air air;
  setUp(() {
    real = Zone.current;
    air = Air();
    Bluetooth.shared = air.phone();
  });
  tearDown(() {
    Bluetooth.shared = Bluetooth();
    Nfc.supported = false;
  });

  /// Lời mời đang hiện, chỉ giữ đường Bluetooth. [old] là bỏ dấu ML-KEM như bản ứng dụng trước 1.6.0.
  PairingOffer shown(WidgetTester t, {bool old = false}) {
    final o = PairingOffer.parse(t.widget<QrBox>(find.byType(QrBox)).data);
    return PairingOffer(id: o.id, psk: o.psk, publicKey: o.publicKey, urls: const [], name: o.name, kemMark: old ? null : o.kemMark, bluetooth: true);
  }

  testWidgets('mời qua Bluetooth: nói rõ đường đi và mức bảo vệ, xong thì máy kia vào danh sách và gỡ ra được', (t) async {
    final s = Screen(t);
    await s.start();
    s.settings.deviceName = 'Máy của An';
    await s.open(const DevicesPage());
    for (final old in [false, true]) {
      await s.tap('Hiện mã trên máy này');
      await s.see(find.byType(QrBox));
      await s.scrollTo(find.textContaining('Qua Bluetooth'));
      expect(shown(t).name, 'Máy của An');
      final guest = real.run(() => BluetoothGuest(air.phone())), name = old ? 'Máy cũ' : 'Điện thoại B';
      late PairingClient client;
      late PairingPayload got;
      final offer = shown(t, old: old);
      await s.other(() async => client = await PairingClient.connect(offer, name: name, device: old ? null : 'ab' * 12, bluetooth: guest.find));
      await s.see(find.text('$name muốn kết nối'));
      expect(find.text('${client.code.substring(0, 3)} ${client.code.substring(3)}'), findsOneWidget);
      final protection = find.textContaining(old ? 'Hãy cập nhật ứng dụng trên máy kia' : 'chống được cả máy tính lượng tử');
      await s.scrollTo(protection);
      expect(protection, findsOneWidget);
      await s.tap('Mã trùng nhau, đồng ý');
      await s.other(() async {
        got = await client.receive();
        await client.send(PairingPayload([acc(old ? 'Zalo' : 'Google', old ? 3 : 2)]));
      });
      await s.see(find.text('Hoàn tất'));
      await s.scrollTo(protection);
      expect(protection, findsOneWidget);
      expect(got.accounts.map((a) => a.issuer), contains('GitHub'));
      await s.tap('Xong');
      guest.close();
    }
    expect([for (final d in s.vault.paired) (d.name, d.quantumSafe, d.route)], [('Máy cũ', false, PairingRoute.bluetooth), ('Điện thoại B', true, PairingRoute.bluetooth)]);
    await s.step(200);
    expect(air.advertised, isNull);
    await s.scrollTo(find.text('Máy cũ'));
    await t.ensureVisible(find.byTooltip('Bỏ khỏi danh sách').first);
    await t.pump();
    await t.tap(find.byTooltip('Bỏ khỏi danh sách').first);
    await s.step();
    await s.tap('Bỏ khỏi danh sách');
    expect(s.vault.paired.single.name, 'Điện thoại B');
    await s.stop();
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('chạm vào máy đang mời: hỏi trước, vẫn phải so sáu số, rồi ghi nhớ là đã chạm', (t) async {
    final s = Screen(t);
    await s.start();
    late PairingHost host;
    await s.other(() async => host = await PairingHost.create(urls: const [], name: 'Máy bàn', bluetooth: BluetoothHost(air.phone()).open));
    addTearDown(host.close);
    s.links.add(Uri.parse('${host.offer}'));
    await s.see(find.text('Kết nối với Máy bàn?'));
    expect(air.guests.any((g) => g.linked), isFalse, reason: 'chưa đồng ý thì chưa liên lạc gì');
    await s.tap('Huỷ');
    s.links.add(Uri.parse('${host.offer}'));
    await s.see(find.text('Kết nối với Máy bàn?'));
    late PairingGuest guest;
    await s.tap('Kết nối');
    await s.other(() async => guest = (await host.waitForGuest(const Duration(seconds: 30)))!);
    await s.see(find.text('Kết nối với Máy bàn'));
    expect(find.text('${guest.code.substring(0, 3)} ${guest.code.substring(3)}'), findsOneWidget);
    expect(s.vault.accounts.length, 1, reason: 'chưa bấm đồng ý thì chưa nhận gì');
    await s.tap('Mã trùng nhau, đồng ý');
    expect((await s.other(() => guest.exchange(PairingPayload([acc('Google', 2)])))).accounts.single.issuer, 'GitHub');
    await s.see(find.text('Hoàn tất'));
    expect(s.vault.accounts.length, 2);
    final d = s.vault.paired.single;
    expect([d.name, d.nfc, d.quantumSafe], ['Máy bàn', true, true]);
    await s.stop();
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('không tới được máy kia vì Bluetooth tắt: nói đúng lý do và thử lại được', (t) async {
    final s = Screen(t);
    await s.start();
    late PairingHost host;
    await s.other(() async => host = await PairingHost.create(urls: const [], name: 'Máy bàn', bluetooth: BluetoothHost(air.phone()).open));
    addTearDown(host.close);
    air.guests.first.state = BluetoothLowEnergyState.poweredOff;
    unawaited(joinDevice(t.element(find.byType(Scaffold).first), code: '${host.offer}'));
    await s.see(find.text('Chưa kết nối được'));
    await s.scrollTo(find.textContaining('Bluetooth đang tắt'));
    air.guests.first.state = BluetoothLowEnergyState.poweredOn;
    await s.tap('Thử lại');
    await s.other(() => host.waitForGuest(const Duration(seconds: 30)));
    await s.see(find.text('Kết nối với Máy bàn'));
    await s.stop();
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('thẻ NFC: ghi mảnh khôi phục có hỏi khi thẻ đang dùng, đọc lại đủ mảnh thì ra mật khẩu', (t) async {
    final s = Screen(t), calls = <String>[];
    Nfc.supported = true;
    Object? answer;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(near, (c) async {
      calls.add(c.method == 'write' ? 'write ${(c.arguments as Map)['replace']}' : c.method);
      return switch (c.method) {
        'state' => 'on',
        'write' => (c.arguments as Map)['replace'] == true ? answer = 'ok' : '!used',
        'read' => answer,
        _ => null,
      };
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(near, null));
    await s.start();
    await t.runAsync(() => s.vault.setLocal(BackupService.passwordKey, 'mật khẩu sao lưu'));
    await s.open(const SharesPage());
    await s.tap('Tạo các mảnh');
    final button = find.byTooltip('Ghi vào thẻ NFC').first;
    await t.ensureVisible(button);
    await t.pump();
    await t.tap(button);
    await s.see(find.textContaining('Thẻ này đang có nội dung khác'));
    await s.tap('Ghi đè');
    await s.see(find.textContaining('Đã ghi mảnh 1'));
    expect(calls.where((c) => c.startsWith('write')), ['write false', 'write true']);

    final shares = splitPassword('mật khẩu cũ', total: 3, need: 2);
    s.links.add(Uri.parse(shares[0].uri));
    await s.see(find.text('Đã có 1 trên 2 mảnh'));
    answer = shares[2].uri;
    await s.tap('Đọc thẻ NFC');
    await s.see(find.text('mật khẩu cũ'));
    // Thẻ có tài khoản thì phải xem lại, không tự thêm.
    s.links.add(Uri.parse('otpauth://totp/Zalo:an?secret=JBSWY3DPEHPK3PXP&issuer=Zalo'));
    await s.step(200);
    expect(s.vault.accounts.length, 1);
    await s.stop();
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('đổi tên máy, rồi dùng lại tên mặc định', (t) async {
    final s = Screen(t);
    await s.start();
    await s.open(const DevicesPage());
    await s.tap('Tên máy này');
    await t.enterText(find.byType(TextField), 'Máy làm việc');
    await s.tap('Lưu');
    expect(s.settings.deviceName, 'Máy làm việc');
    await s.scrollTo(find.text('Máy làm việc'));
    await t.tap(find.byTooltip('Dùng lại tên mặc định'));
    await s.step();
    expect(await t.runAsync(() => deviceNameOf(s.settings)), Platform.localHostname);
    await s.stop();
  });
}
