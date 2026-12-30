import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/src/app.dart';
import 'package:hitechcloud_2fa/src/data/settings.dart';
import 'package:hitechcloud_2fa/src/data/vault.dart';
import 'package:hitechcloud_2fa/src/ui/account_card.dart';
import 'package:integration_test/integration_test.dart';

import '../test/fake_device.dart';

/// Đi trọn các luồng chính trên ứng dụng thật: giao diện, mã hoá và tệp đều thật, chỉ thay kho khoá và
/// hộp chọn tệp. Đặt SHOTS=thư-mục để lưu ảnh màn hình.
///
///     xvfb-run flutter test integration_test/app_test.dart -d linux
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  final shots = Platform.environment['SHOTS'];
  final root = GlobalKey();
  late Directory dir;
  late FakeDevice device;
  late Settings settings;
  late Vault vault;
  late StreamController<Uri> links;

  Future<void> wait(WidgetTester t, [int ms = 500]) => t.pump(Duration(milliseconds: ms));

  Future<void> shot(WidgetTester t, String name) async {
    if (shots == null) return;
    await wait(t);
    final b = root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await b.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$shots/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  }

  /// Chờ tới khi thấy [f]. Các phép tính khoá chạy thật nên thời gian không cố định.
  Future<void> until(WidgetTester t, Finder f) async {
    for (var i = 0; i < 300; i++) {
      await t.pump(const Duration(milliseconds: 100));
      if (f.evaluate().isNotEmpty) return wait(t, 400);
    }
    await shot(t, 'loi');
    fail('Không thấy $f');
  }

  Future<void> start(WidgetTester t, {Size size = const Size(400, 840), String language = 'vi'}) async {
    dir = Directory.systemTemp.createTempSync('htc2fa');
    device = FakeDevice(dir);
    settings = await Settings.load(dir);
    settings.language = language;
    vault = Vault(device, dir);
    links = StreamController();
    // Bàn phím giả: bàn phím thật của máy chạy thử có thể ghi đè chữ vừa gõ.
    binding.testTextInput.register();
    await binding.setSurfaceSize(size);
    await t.pumpWidget(RepaintBoundary(
        key: root, child: AuthenticatorApp(device: device, vault: vault, settings: settings, links: links.stream)));
    await vault.init();
    await wait(t);
  }

  /// Bấm khi [f] đã đứng yên và không bị che, vì trang và bảng chọn trượt vào mất một lúc.
  Future<void> tap(WidgetTester t, Finder f) async {
    await until(t, f);
    await t.ensureVisible(f.last);
    Offset? last;
    for (var i = 0; i < 50; i++) {
      await t.pump(const Duration(milliseconds: 50));
      final hit = f.hitTestable();
      if (hit.evaluate().isEmpty) continue;
      final at = t.getCenter(hit.first);
      if (at == last) {
        await t.tapAt(at);
        return wait(t);
      }
      last = at;
    }
    await shot(t, 'loi');
    fail('Không bấm được $f');
  }

  Future<void> type(WidgetTester t, String label, String text) async {
    await t.enterText(find.widgetWithText(TextField, label).last, text);
    await wait(t, 100);
  }

  final sample = [
    for (final (i, n, s) in [
      ('HiTechCloud', 'an@hitechcloud.vn', 'JBSWY3DPEHPK3PXP'),
      ('HiTechCloud VPN', 'quantri', 'KRSXG5CTMVRXEZLU'),
      ('Google', 'an.nguyen@gmail.com', 'GEZDGNBVGY3TQOJQ'),
      ('GitHub', 'hitechcloudvn', 'MFRGGZDFMZTWQ2LK'),
      ('Microsoft', 'an@congty.vn', 'NBSWY3DPO5XXE3DE'),
      ('Cloudflare', 'an@hitechcloud.vn', 'ONSWG4TFOQQGC3DB'),
    ])
      Account(issuer: i, name: n, secret: base32Decode(s), tags: i.startsWith('HiTech') || i == 'GitHub' ? const ['Công việc'] : const ['Cá nhân']),
  ];

  testWidgets('chào, thêm bằng khoá, chép mã, sửa, xoá, hoàn tác', (t) async {
    await start(t);
    await shot(t, '01-chao');
    await tap(t, find.text('Bắt đầu'));
    await until(t, find.text('Chưa có tài khoản nào'));
    await shot(t, '02-trong');
    await tap(t, find.byType(FloatingActionButton));
    await shot(t, '03-them');
    await tap(t, find.text('Nhập khoá thiết lập'));
    await type(t, 'Dịch vụ', 'HiTechCloud');
    await type(t, 'Tên tài khoản', 'an@hitechcloud.vn');
    await type(t, 'Khoá bí mật', 'sai!');
    await tap(t, find.text('Lưu'));
    expect(find.textContaining('Khoá không đúng'), findsOneWidget);
    await type(t, 'Khoá bí mật', 'jbsw y3dp ehpk 3pxp');
    await shot(t, '04-nhap-khoa');
    await tap(t, find.text('Lưu'));
    await until(t, find.byType(AccountCard));

    await tap(t, find.byType(AccountCard));
    final copied = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    final a = vault.accounts.single, now = DateTime.now();
    expect([generateCode(a, now), generateCode(a, now.add(const Duration(seconds: 30))), generateCode(a, now.subtract(const Duration(seconds: 30)))], contains(copied));
    expect(a.usageCount, 1);

    await tap(t, find.byTooltip('Thao tác khác'));
    await shot(t, '05-thao-tac');
    await tap(t, find.text('Sửa'));
    await type(t, 'Nhãn', 'Công việc, Công việc, Máy chủ');
    await tap(t, find.text('Lưu'));
    expect(vault.accounts.single.tags, ['Công việc', 'Máy chủ']);

    await tap(t, find.byTooltip('Thao tác khác'));
    await tap(t, find.text('Chuyển vào thùng rác'));
    await tap(t, find.widgetWithText(FilledButton, 'Chuyển vào thùng rác'));
    await wait(t);
    expect(vault.accounts, isEmpty);
    await tap(t, find.text('Hoàn tác'));
    expect(vault.accounts, hasLength(1));
  });

  testWidgets('danh sách: tìm, lọc nhãn, ẩn mã, giao diện tối và màn hình rộng', (t) async {
    await start(t);
    await vault.create();
    await vault.add(sample);
    settings.hideBackupHint = true;
    await wait(t);
    await shot(t, '10-danh-sach');
    await t.enterText(find.byType(TextField).first, 'hitech');
    await wait(t);
    // Khớp cả tên dịch vụ lẫn tên tài khoản.
    expect(find.byType(AccountCard), findsNWidgets(4));
    await tap(t, find.byTooltip('Xoá nội dung'));
    await tap(t, find.widgetWithText(ChoiceChip, 'Cá nhân'));
    expect(find.byType(AccountCard), findsNWidgets(3));
    await tap(t, find.widgetWithText(ChoiceChip, 'Tất cả'));
    settings.hideCodes = true;
    await wait(t);
    expect(find.textContaining('•'), findsWidgets);
    settings
      ..hideCodes = false
      ..theme = ThemeMode.dark;
    await shot(t, '11-danh-sach-toi');
    await binding.setSurfaceSize(const Size(1180, 760));
    await shot(t, '12-may-tinh-toi');
    settings.theme = ThemeMode.light;
    await shot(t, '13-may-tinh');
    // Màn hình nhỏ kèm cỡ chữ lớn không được tràn.
    await binding.setSurfaceSize(const Size(320, 640));
    binding.platformDispatcher.textScaleFactorTestValue = 1.6;
    await shot(t, '14-chu-lon');
    binding.platformDispatcher.clearTextScaleFactorTestValue();
  });

  testWidgets('đặt mật khẩu, khoá, mở lại', (t) async {
    await start(t);
    await vault.create();
    await vault.add(sample);
    await wait(t);
    await tap(t, find.byTooltip('Trình đơn'));
    await shot(t, '20-trinh-don');
    await tap(t, find.text('Cài đặt'));
    await shot(t, '21-cai-dat');
    await tap(t, find.text('Mật khẩu ứng dụng'));
    await type(t, 'Mật khẩu', 'abc');
    await tap(t, find.text('Đồng ý'));
    expect(find.textContaining('ít nhất 6'), findsOneWidget);
    await type(t, 'Mật khẩu', 'mậtkhẩu1');
    await type(t, 'Nhập lại mật khẩu', 'mậtkhẩu1');
    await tap(t, find.text('Đồng ý'));
    await until(t, find.text('Đã lưu'));
    expect(vault.hasPassword, isTrue);
    await vault.lock();
    await until(t, find.text('Đang khoá'));
    expect(find.byType(AccountCard), findsNothing);
    await shot(t, '22-khoa');
    await type(t, 'Mật khẩu', 'sai rồi');
    await tap(t, find.text('Mở khoá'));
    await until(t, find.text('Sai mật khẩu'));
    await type(t, 'Mật khẩu', 'mậtkhẩu1');
    await tap(t, find.text('Mở khoá'));
    await until(t, find.byType(AccountCard));
  });

  testWidgets('nhập tệp có mật khẩu, xem lại, xuất, khôi phục', (t) async {
    await start(t);
    await vault.create();
    await vault.add(sample.take(1).toList());
    await wait(t);
    device.nextFile = File('packages/authcore/test/fixtures/aegis_encrypted.json').readAsBytesSync();
    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Nhập tài khoản'));
    await shot(t, '30-nhap');
    await tap(t, find.text('Chọn tệp để nhập'));
    await until(t, find.text('Mở tệp Aegis'));
    await type(t, 'Mật khẩu', 'sai');
    await tap(t, find.text('Đồng ý'));
    await until(t, find.text('Sai mật khẩu'));
    await type(t, 'Mật khẩu', 'mật khẩu 123');
    await tap(t, find.text('Đồng ý'));
    await until(t, find.text('Nhập từ Aegis'));
    await shot(t, '31-xem-lai');
    await tap(t, find.textContaining(RegExp(r'^Thêm \d+ tài khoản')));
    await until(t, find.byType(AccountCard));
    expect(vault.accounts, hasLength(4));

    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Xuất và chuyển mã'));
    await shot(t, '32-xuat');
    await tap(t, find.text('Tệp sao lưu có mật khẩu'));
    await type(t, 'Mật khẩu', 'mật khẩu sao lưu');
    await type(t, 'Nhập lại mật khẩu', 'mật khẩu sao lưu');
    await tap(t, find.text('Đồng ý'));
    await until(t, find.text('Đã lưu tệp'));
    final (accounts, _) = await BackupEnvelope.decrypt(device.saved.values.single, 'mật khẩu sao lưu');
    expect(accounts, hasLength(4));

    await tap(t, find.text('Chuyển bằng mã QR'));
    await tap(t, find.textContaining('Tạo mã QR cho'));
    await shot(t, '33-chuyen-qr');
    await tap(t, find.text('Xong'));

    await vault.deleteForever(vault.accounts);
    device.nextFile = device.saved.values.single;
    await tap(t, find.text('Nhập từ ứng dụng khác'));
    await tap(t, find.text('Chọn tệp để nhập'));
    await until(t, find.textContaining('Mở tệp HiTechCloud'));
    await type(t, 'Mật khẩu', 'mật khẩu sao lưu');
    await tap(t, find.text('Đồng ý'));
    await until(t, find.text('Khôi phục bản sao lưu'));
    await tap(t, find.widgetWithText(FilledButton, 'Khôi phục'));
    await until(t, find.byType(AccountCard));
    expect(vault.accounts, hasLength(4));
  });

  testWidgets('bật sao lưu và đồng bộ qua thư mục', (t) async {
    await start(t, size: const Size(900, 900));
    await vault.create();
    await vault.add(sample);
    final cloud = Directory('${dir.path}/cloud')..createSync();
    device.nextFolder = cloud.path;
    await wait(t);
    await tap(t, find.text('Sao lưu và đồng bộ'));
    await shot(t, '40-dong-bo');
    await tap(t, find.text('Thư mục trên máy tính'));
    await until(t, find.text('Đặt mật khẩu sao lưu'));
    await type(t, 'Mật khẩu', 'mật khẩu sao lưu');
    await type(t, 'Nhập lại mật khẩu', 'mật khẩu sao lưu');
    await tap(t, find.text('Đồng ý'));
    await until(t, find.text('Đồng bộ ngay'));
    await shot(t, '41-da-ket-noi');
    final (list, _) = await BackupEnvelope.decrypt(File('${cloud.path}/$remoteFileName').readAsBytesSync(), 'mật khẩu sao lưu');
    expect(list, hasLength(sample.length));
  });

  testWidgets('liên kết otpauth từ ứng dụng khác phải được xác nhận; tiếng Anh', (t) async {
    await start(t, language: 'en');
    await vault.create();
    await wait(t);
    links.add(Uri.parse('otpauth://totp/HiTechCloud%20WAF:an?secret=JBSWY3DPEHPK3PXP&issuer=HiTechCloud%20WAF'));
    await until(t, find.text('Review before adding'));
    expect(vault.accounts, isEmpty);
    await tap(t, find.text('Add 1 account'));
    await until(t, find.byType(AccountCard));
    expect(vault.accounts.single.issuer, 'HiTechCloud WAF');
    await shot(t, '50-english');
    // Tệp hỏng báo lỗi bằng đúng ngôn ngữ.
    device.nextFile = utf8.encode('{"a":1}');
    await tap(t, find.byTooltip('Menu'));
    await tap(t, find.text('Import accounts'));
    await tap(t, find.text('Choose a file to import'));
    await until(t, find.text('This file format is not recognised'));
  });
}
