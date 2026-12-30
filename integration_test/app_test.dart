import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:authcore/authcore.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/src/app.dart';
import 'package:hitechcloud_2fa/src/data/backup.dart';
import 'package:hitechcloud_2fa/src/data/browser.dart';
import 'package:hitechcloud_2fa/src/data/pairing.dart';
import 'package:hitechcloud_2fa/src/data/settings.dart';
import 'package:hitechcloud_2fa/src/data/vault.dart';
import 'package:hitechcloud_2fa/src/ui/account_card.dart';
import 'package:hitechcloud_2fa/src/ui/activity_page.dart';
import 'package:hitechcloud_2fa/src/ui/browser_page.dart';
import 'package:hitechcloud_2fa/src/ui/check_page.dart';
import 'package:hitechcloud_2fa/src/ui/devices_page.dart';
import 'package:hitechcloud_2fa/src/ui/directory_page.dart';
import 'package:hitechcloud_2fa/src/ui/edit_page.dart';
import 'package:hitechcloud_2fa/src/ui/export_page.dart';
import 'package:hitechcloud_2fa/src/ui/health_page.dart';
import 'package:hitechcloud_2fa/src/ui/home_page.dart';
import 'package:hitechcloud_2fa/src/ui/import_page.dart';
import 'package:hitechcloud_2fa/src/ui/languages.dart';
import 'package:hitechcloud_2fa/src/ui/lend_page.dart';
import 'package:hitechcloud_2fa/src/ui/password_page.dart';
import 'package:hitechcloud_2fa/src/ui/settings_page.dart';
import 'package:hitechcloud_2fa/src/ui/shares_page.dart';
import 'package:hitechcloud_2fa/src/ui/sync_page.dart';
import 'package:hitechcloud_2fa/src/ui/tag_style.dart';
import 'package:hitechcloud_2fa/src/ui/tags_page.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:relay/relay.dart';

import '../test/browser_test.dart' show qrPng;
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

  /// [fresh]: chờ sang mã mới để ảnh không rơi vào vài giây cuối, khi chữ số đổi sang đỏ.
  Future<void> shot(WidgetTester t, String name, {bool fresh = false}) async {
    if (shots == null) return;
    await wait(t);
    while (fresh && (DateTime.now().second % 30 > 20 || DateTime.now().second % 30 == 0)) {
      await wait(t);
    }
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
    // Thấy rồi thì không cuộn: cuộn đưa nó lên đầu trang, đẩy các nút phía trên ra khỏi cây.
    if (f.hitTestable().evaluate().isEmpty) await t.ensureVisible(f.last);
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
    await wait(t);
    expect(find.textContaining('Khoá không đúng'), findsNothing);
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
    await shot(t, '10-danh-sach', fresh: true);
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
    await shot(t, '13-may-tinh', fresh: true);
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
    expect(find.textContaining('ít nhất 8'), findsOneWidget);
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

    // Biết mã PIN của máy mà không biết mật khẩu thì không mở thêm lối vào được.
    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Cài đặt'));
    await tap(t, find.byIcon(Icons.fingerprint));
    await until(t, find.text('Đồng ý'));
    expect([device.authCalls, vault.deviceAuth], [0, false]);
    await type(t, 'Mật khẩu', 'mậtkhẩu1');
    await tap(t, find.text('Đồng ý'));
    for (var i = 0; i < 50 && !vault.deviceAuth; i++) {
      await wait(t, 100);
    }
    expect([device.authCalls, vault.deviceAuth], [1, true]);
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
    expect(vault.accounts, hasLength(5));

    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Xuất và chuyển mã'));
    await shot(t, '32-xuat');
    await tap(t, find.text('Tệp sao lưu có mật khẩu'));
    await type(t, 'Mật khẩu', 'mật khẩu sao lưu');
    await type(t, 'Nhập lại mật khẩu', 'mật khẩu sao lưu');
    await tap(t, find.text('Đồng ý'));
    await until(t, find.text('Đã lưu tệp'));
    final (accounts, _) = await BackupEnvelope.decrypt(device.saved.values.single, 'mật khẩu sao lưu');
    expect(accounts, hasLength(5));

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
    await until(t, find.text('Nội dung bản sao lưu'));
    await tap(t, find.textContaining(RegExp(r'^Khôi phục \d+ mục')));
    await until(t, find.byType(AccountCard));
    expect(vault.accounts, hasLength(5));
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

  testWidgets('chọn nhiều, mã dự phòng, phóng to, kiểm tra bảo mật, nhật ký, nhãn', (t) async {
    await start(t);
    await vault.create();
    await vault.add(sample);
    settings.hideBackupHint = true;
    await wait(t);
    await t.longPress(find.text('Google'));
    await wait(t);
    await tap(t, find.text('GitHub'));
    expect(find.text('Đã chọn 2'), findsOneWidget);
    await shot(t, '60-chon-nhieu', fresh: true);
    await tap(t, find.byType(PopupMenuButton<VoidCallback>));
    await tap(t, find.text('Gắn nhãn'));
    await type(t, 'Nhãn', 'Quan trọng');
    await tap(t, find.text('Lưu'));
    expect(vault.accounts.where((a) => a.tags.contains('Quan trọng')).map((a) => a.issuer), ['Google', 'GitHub']);

    // Tìm không dấu theo nhãn.
    await t.enterText(find.byType(TextField).first, 'quan trong');
    await wait(t);
    expect(find.byType(AccountCard), findsNWidgets(2));
    await tap(t, find.byTooltip('Xoá nội dung'));

    await tap(t, find.byTooltip('Thao tác khác').first);
    await tap(t, find.text('Mã dự phòng'));
    await tap(t, find.byType(FloatingActionButton));
    await t.enterText(find.byType(TextField).last, '1. aaaa-1111\n2. bbbb-2222\naaaa-1111');
    await tap(t, find.text('Lưu'));
    await tap(t, find.text('aaaa-1111'));
    await until(t, find.textContaining('Còn 1/2 mã'));
    await shot(t, '61-ma-du-phong');
    await tap(t, find.byType(BackButton));
    await tap(t, find.byTooltip('Thao tác khác').first);
    await tap(t, find.text('Phóng to mã'));
    await shot(t, '62-phong-to', fresh: true);
    await tap(t, find.byType(CloseButton));

    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Kiểm tra bảo mật'));
    await wait(t, 1200);
    await shot(t, '63-kiem-tra');
    await tap(t, find.byType(BackButton));
    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Quản lý nhãn'));
    await tap(t, find.text('Quan trọng'));
    await type(t, 'Nhãn', 'Công việc');
    await tap(t, find.text('Lưu'));
    await until(t, find.text('4 tài khoản'));
    expect(vault.tags, ['Cá nhân', 'Công việc']);
    await tap(t, find.byType(BackButton));

    // Chuyển cả nhóm vào thùng rác rồi lấy lại.
    await t.longPress(find.text('Google'));
    await wait(t);
    await tap(t, find.text('Cloudflare'));
    await tap(t, find.byTooltip('Chuyển vào thùng rác'));
    await tap(t, find.widgetWithText(FilledButton, 'Chuyển vào thùng rác'));
    expect(vault.trash, hasLength(2));
    await tap(t, find.text('Hoàn tác'));
    expect(vault.accounts, hasLength(6));
    settings
      ..compact = true
      ..accent = Accent.jade
      ..theme = ThemeMode.dark
      ..pureBlack = true;
    await shot(t, '64-gon-den', fresh: true);
    await binding.setSurfaceSize(const Size(320, 640));
    binding.platformDispatcher.textScaleFactorTestValue = 1.6;
    await shot(t, '65-gon-chu-lon');
    binding.platformDispatcher.clearTextScaleFactorTestValue();
  });

  testWidgets('sao lưu tự động rồi quay lại bản cũ; xuất bản in; đổi thao tác đều phải xác nhận', (t) async {
    await start(t, size: const Size(900, 1000));
    await vault.create();
    await vault.add(sample);
    await vault.setLock(password: null, deviceAuth: true);
    await wait(t);
    device.authResult = false;
    await tap(t, find.text('Sao lưu và đồng bộ'));
    await tap(t, find.byType(Switch));
    expect(find.text('Đặt mật khẩu sao lưu'), findsNothing, reason: 'chưa xác nhận thì không được đổi gì');
    device.authResult = true;
    await tap(t, find.byType(Switch));
    await type(t, 'Mật khẩu', 'mật khẩu sao lưu');
    await type(t, 'Nhập lại mật khẩu', 'mật khẩu sao lưu');
    await tap(t, find.text('Đồng ý'));
    await until(t, find.text('Các bản sao lưu trên máy'));
    // Coi bản vừa ghi là của hôm trước: bản trong ngày bị ghi đè ngay sau khi xoá.
    while (settings.lastBackup == 0) {
      await wait(t);
    }
    final folder = BackupService.defaultFolder(dir), file = (await BackupService.list(folder)).single;
    file.renameSync('${folder.path}/${BackupService.fileName(DateTime(2026, 1, 2))}');
    await vault.deleteForever(vault.accounts.take(2).toList());
    await tap(t, find.text('Các bản sao lưu trên máy'));
    await shot(t, '70-ban-sao-luu');
    await tap(t, find.byIcon(Icons.calendar_today_outlined));
    await until(t, find.text('Nội dung bản sao lưu'));
    await tap(t, find.textContaining(RegExp(r'^Khôi phục \d+ mục')));
    await until(t, find.byType(AccountCard));
    expect(vault.accounts, hasLength(sample.length));

    await tap(t, find.text('Xuất và chuyển mã'));
    await tap(t, find.text('Bản in giấy (HTML)'));
    await tap(t, find.text('Vẫn xuất'));
    await until(t, find.text('Đã lưu tệp'));
    expect(utf8.decode(device.saved.values.single), contains('<svg'));
    if (shots != null) File('$shots/ban-in.html').writeAsBytesSync(device.saved.values.single);
    await tap(t, find.byType(BackButton));
    await tap(t, find.text('Cài đặt'));
    await tap(t, find.text('Nhật ký bảo mật'));
    expect(find.text('Khôi phục 2 tài khoản từ bản sao lưu'), findsOneWidget);
    expect(find.text('Xuất 6 tài khoản không mã hoá'), findsOneWidget);
    await shot(t, '71-nhat-ky');
  });

  testWidgets('mời máy khác: máy kia gõ mã, so mã, rồi luôn đồng bộ', (t) async {
    await start(t);
    await vault.create();
    await vault.add(sample);
    await wait(t);
    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Thiết bị của bạn'));
    await shot(t, '80-thiet-bi');
    await tap(t, find.text('Hiện mã trên máy này'));
    final shown = find.textContaining(RegExp(r'^[0-9A-Z]{5}-[0-9A-Z]{5}-[0-9A-Z]{4}$'));
    await until(t, shown);
    await tap(t, find.byType(Switch));
    await type(t, 'Mật khẩu', 'mật khẩu sao lưu');
    await type(t, 'Nhập lại mật khẩu', 'mật khẩu sao lưu');
    await tap(t, find.text('Đồng ý'));
    await until(t, shown);
    await shot(t, '81-moi');
    final code = t.widget<EditableText>(shown).controller.text;

    // Kiểm thử đóng vai chiếc điện thoại: chỉ biết mã gõ tay.
    final offer = await PairingClient.lookup(PairingCode.parse(code), mine: await lanAddresses());
    final phone = await PairingClient.connect(offer, name: 'Điện thoại của An');
    await until(t, find.text('Điện thoại của An muốn kết nối'));
    expect(find.text('${phone.code.substring(0, 3)} ${phone.code.substring(3)}'), findsOneWidget);
    await shot(t, '82-so-ma');
    final received = phone.receive();
    await tap(t, find.text('Mã trùng nhau, đồng ý'));
    final p = await received;
    expect([p.accounts.length, p.password], [sample.length, 'mật khẩu sao lưu']);
    await phone.send(PairingPayload([Account(issuer: 'Zalo', name: 'an', secret: base32Decode('MFZWIZTHNBVGW3DN'))]));
    await until(t, find.text('Hoàn tất'));
    await shot(t, '83-xong');
    await tap(t, find.text('Xong'));
    expect(vault.accounts.map((a) => a.issuer), contains('Zalo'));

    // Điện thoại thêm một tài khoản vào kho chung: ứng dụng phải tự hiện ra, không cần bấm gì.
    final c = p.sync!;
    final store = RelayStore(url: c['url']! as String, id: c['id']! as String, secret: c['secret']! as String, key: c['key']! as String);
    await syncOnce(store: store, local: [Account(issuer: 'Tiki', name: 'an', secret: base32Decode('ONSWG4TFOQQGC3DB'))], password: p.password!);
    for (var i = 0; i < 100 && !vault.accounts.any((a) => a.issuer == 'Tiki'); i++) {
      await wait(t, 100);
    }
    expect(vault.accounts.map((a) => a.issuer), contains('Tiki'));
    phone.close();
  });

  testWidgets('máy mới lấy dữ liệu từ máy đã cài bằng mã gõ tay', (t) async {
    await start(t);
    final server = RelayServer();
    await server.start(InternetAddress.anyIPv4, PairingCode.firstPort + 5);
    final ip = (await lanAddresses()).first;
    final host = await PairingHost.create(urls: ['http://$ip:${server.port}'], name: 'Máy tính của An');
    final arriving = host.waitForGuest(const Duration(minutes: 1));
    await tap(t, find.text('Lấy từ máy đã cài'));
    await type(t, 'Mã kết nối', 'ABC');
    await tap(t, find.text('Kết nối'));
    expect(find.textContaining('14 chữ và số'), findsOneWidget);
    await type(t, 'Mã kết nối', '${host.code}'.toLowerCase());
    await shot(t, '84-nhap-ma');
    await tap(t, find.text('Kết nối'));
    await until(t, find.text('Kết nối với Máy tính của An'));
    final guest = (await arriving)!;
    expect(find.text('${guest.code.substring(0, 3)} ${guest.code.substring(3)}'), findsOneWidget);
    await shot(t, '85-dong-y');
    final theirs = guest.exchange(PairingPayload(sample));
    await tap(t, find.text('Mã trùng nhau, đồng ý'));
    expect((await theirs).accounts, isEmpty);
    await until(t, find.text('Nhận thêm ${sample.length} tài khoản'));
    await tap(t, find.text('Xong'));
    await until(t, find.byType(AccountCard));
    expect(vault.accounts, hasLength(sample.length));
    host.close();
    await server.close();
  });

  testWidgets('ẩn tài khoản, tạo mật khẩu, chia rồi ghép mảnh khôi phục', (t) async {
    await start(t);
    await vault.create();
    await vault.add(sample.take(3).toList());
    await vault.setLocal('backupPassword', 'mật khẩu sao lưu');
    settings.hideBackupHint = true;
    await wait(t);
    await tap(t, find.byTooltip('Thao tác khác').first);
    await tap(t, find.text('Ẩn khỏi danh sách'));
    expect(find.byType(AccountCard), findsNWidgets(2));
    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Tài khoản ẩn'));
    expect(find.byType(AccountCard), findsOneWidget);
    await shot(t, '86-an');
    await tap(t, find.byType(BackButton));

    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Tạo mật khẩu'));
    await shot(t, '87-mat-khau');
    await tap(t, find.text('Chép'));
    expect((await Clipboard.getData(Clipboard.kTextPlain))?.text, hasLength(20));
    await tap(t, find.text('Cụm từ dễ gõ'));
    await shot(t, '87-cum-tu');
    await tap(t, find.text('Chép'));
    expect((await Clipboard.getData(Clipboard.kTextPlain))?.text, matches(r'^[a-z]+(-[a-z]+){3}$'));
    await tap(t, find.byType(BackButton));

    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Sao lưu và đồng bộ'));
    await tap(t, find.text('Chia mảnh khôi phục'));
    await shot(t, '88-chia-manh');
    await tap(t, find.text('Tạo các mảnh'));
    await shot(t, '89-cac-manh');
    final pieces = [for (final w in t.widgetList<SelectableText>(find.byType(SelectableText))) w.data!].where((s) => s.startsWith('HTCS')).toList();
    unawaited(Navigator.of(t.element(find.byType(SharesPage))).push(MaterialPageRoute<void>(builder: (_) => const JoinSharesPage())));
    await wait(t);
    for (final p in pieces.take(2)) {
      await type(t, 'Nội dung mảnh', p);
      await tap(t, find.text('Thêm'));
    }
    expect(find.text('mật khẩu sao lưu'), findsOneWidget);
  });

  testWidgets('gom nhóm, cỡ mã, phím tắt, ghim và ẩn cả nhóm, gộp mục trùng', (t) async {
    await start(t);
    await vault.create();
    await vault.add(sample);
    settings.hideBackupHint = true;
    await wait(t);
    await tap(t, find.byTooltip('Sắp xếp'));
    await tap(t, find.widgetWithText(CheckedPopupMenuItem<Object>, 'Theo nhãn'));
    await tap(t, find.byTooltip('Sắp xếp'));
    await tap(t, find.widgetWithText(CheckedPopupMenuItem<Object>, 'Theo tên'));
    // Nhóm Cá nhân đứng trước nhóm Công việc.
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.digit4);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await wait(t);
    final fourth = vault.accounts.firstWhere((a) => a.issuer == 'GitHub');
    // Lúc so có thể đã sang mã mới, và mã sắp hết hạn thì ứng dụng chép luôn mã kế tiếp.
    final now = DateTime.now();
    expect([for (final d in [-30, 0, 30]) generateCode(fourth, now.add(Duration(seconds: d)))],
        contains((await Clipboard.getData(Clipboard.kTextPlain))?.text));
    // Lên đầu danh sách, chờ thông báo đã chép tắt đi.
    await t.drag(find.byType(CustomScrollView), const Offset(0, 600));
    await wait(t, 5000);
    await shot(t, '90-gom-nhom', fresh: true);
    settings
      ..codeSize = 150
      ..theme = ThemeMode.dark;
    await shot(t, '91-co-ma', fresh: true);
    await binding.setSurfaceSize(const Size(320, 640));
    binding.platformDispatcher.textScaleFactorTestValue = 1.6;
    await shot(t, '92-co-ma-chu-lon');
    binding.platformDispatcher.clearTextScaleFactorTestValue();
    await binding.setSurfaceSize(const Size(400, 840));
    settings
      ..codeSize = 100
      ..listGroup = ListGroup.none
      ..theme = ThemeMode.light;

    await t.ensureVisible(find.text('Cloudflare'));
    await wait(t);
    await t.drag(find.byType(CustomScrollView), const Offset(0, 600));
    await wait(t, 1000);
    await t.longPress(find.text('Cloudflare'));
    await wait(t);
    await tap(t, find.text('GitHub'));
    await tap(t, find.byType(PopupMenuButton<VoidCallback>));
    await tap(t, find.text('Ghim lên đầu'));
    expect([for (final a in vault.accounts) if (a.pinned) a.issuer], unorderedEquals(['Cloudflare', 'GitHub']));
    await t.ensureVisible(find.text('Cloudflare'));
    await wait(t);
    await t.drag(find.byType(CustomScrollView), const Offset(0, 600));
    await wait(t, 1000);
    await t.longPress(find.text('Cloudflare'));
    await wait(t);
    await tap(t, find.text('GitHub'));
    await tap(t, find.byType(PopupMenuButton<VoidCallback>));
    await tap(t, find.text('Ẩn khỏi danh sách'));
    expect(find.byType(AccountCard), findsNWidgets(4));

    // Cùng một khoá nằm ở hai mục: gộp lại, mục thừa vào thùng rác.
    await vault.add([Account(issuer: 'Google', name: 'bản cũ', secret: sample[2].secret, tags: const ['Cũ'])]);
    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Kiểm tra bảo mật'));
    await tap(t, find.text('Gộp các mục trùng'));
    await tap(t, find.widgetWithText(FilledButton, 'Gộp các mục trùng'));
    await until(t, find.text('Đã gộp các mục trùng'));
    expect(vault.trash, hasLength(1));
    expect(vault.accounts.singleWhere((a) => a.issuer == 'Google').tags, unorderedEquals(['Cá nhân', 'Cũ']));
  });

  testWidgets('cho mượn mã, danh bạ dịch vụ, kết nối trình duyệt và hỏi trước khi gửi', (t) async {
    await start(t, size: const Size(1180, 760));
    await vault.create();
    await vault.add(sample);
    settings.hideBackupHint = true;
    await wait(t);
    await binding.setSurfaceSize(const Size(400, 840));
    await wait(t);
    await tap(t, find.byTooltip('Thao tác khác').first);
    await tap(t, find.text('Cho mượn mã'));
    await tap(t, find.text('15 phút'));
    await shot(t, '93-cho-muon');
    final before = DateTime.now();
    await tap(t, find.text('Chép danh sách mã'));
    final lines = (await Clipboard.getData(Clipboard.kTextPlain))!.text!.split('\n');
    expect(lines.length, inInclusiveRange(32, 33));
    // Mã có thể vừa đổi giữa lúc chép và lúc xét.
    expect(lines.last, anyOf([for (final at in [before, DateTime.now()]) endsWith(generateCode(sample.first, at.add(const Duration(minutes: 15))))]));
    await tap(t, find.byType(BackButton));

    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Bật 2FA ở đâu'));
    await shot(t, '94-danh-ba');
    await type(t, 'Tìm kiếm', 'cloudfl');
    await tap(t, find.text('Cloudflare'));
    expect(device.opened.single, startsWith('https://dash.cloudflare.com'));
    await tap(t, find.byType(BackButton));

    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Tiện ích trình duyệt'));
    await tap(t, find.widgetWithText(FilledButton, 'Kết nối trình duyệt'));
    await until(t, find.byType(SelectableText));
    await shot(t, '95-ma-trinh-duyet');
    final code = t.widget<SelectableText>(find.byType(SelectableText)).data!.replaceAll('-', '');
    Future<String> post(String path, Map<String, Object?> body) async {
      final r = await (await HttpClient().post('127.0.0.1', BrowserService.ports.first, path)
            ..write(jsonEncode(body)))
          .close();
      return utf8.decodeStream(r);
    }

    final nonce = randomBytes(16), pairKey = await BrowserLink.pairKey(code, nonce);
    final paired = await BrowserLink.decode(pairKey, 'paired',
        await post('/v1/pair', {'n': base64.encode(nonce), 'd': await BrowserLink.encode(pairKey, 'pair', {'name': 'Firefox'})}));
    await until(t, find.text('Đã kết nối Firefox'));
    await tap(t, find.text('Hỏi trước khi gửi mã'));
    final key = base64.decode(paired['key'] as String), github = vault.accounts.firstWhere((a) => a.issuer == 'GitHub');
    final answer = post('/v1/ask', {
      'id': paired['id'],
      'd': await BrowserLink.encode(key, 'ask',
          {'op': 'code', 'account': github.id, 'host': 'github.com', 'r': 'mot', 't': DateTime.now().millisecondsSinceEpoch}),
    });
    await until(t, find.text('Gửi mã GitHub (hitechcloudvn)?'));
    await shot(t, '96-hoi-truoc');
    await tap(t, find.text('Gửi mã'));
    expect((await BrowserLink.decode(key, 'answer|mot', await answer))['code'], hasLength(6));
    await wait(t, 4500);
    await shot(t, '97-trinh-duyet');
    await tap(t, find.text('Gỡ'));
    await tap(t, find.widgetWithText(FilledButton, 'Gỡ'));
    await until(t, find.text('Chưa kết nối trình duyệt nào'));
  });

  testWidgets('đối chiếu mã, biểu tượng từ ảnh, thả tệp vào cửa sổ, phím tắt mở ô tìm', (t) async {
    await start(t);
    await vault.create();
    await vault.add(sample);
    settings.hideBackupHint = true;
    await wait(t);

    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Đối chiếu mã'));
    final github = sample[3];
    await type(t, 'Mã cần đối chiếu', generateCode(github, DateTime.now().subtract(const Duration(minutes: 3))));
    await until(t, find.textContaining('GitHub'));
    expect(find.textContaining('Khớp với mã của 3:00 trước'), findsOneWidget);
    await shot(t, '100-doi-chieu');
    await type(t, 'Mã cần đối chiếu', generateCode(github, DateTime.now()));
    expect(find.textContaining('Khớp, đồng hồ'), findsOneWidget);
    await tap(t, find.byType(BackButton));

    final photo = img.Image(width: 640, height: 480);
    img.fill(photo, color: img.ColorRgb8(255, 196, 0));
    img.fillCircle(photo, x: 320, y: 240, radius: 150, color: img.ColorRgb8(20, 30, 70));
    device.nextFile = img.encodePng(photo);
    await tap(t, find.byTooltip('Thao tác khác').first);
    await tap(t, find.text('Sửa'));
    await tap(t, find.byTooltip('Đổi biểu tượng'));
    await shot(t, '101-bieu-tuong');
    await tap(t, find.text('Chọn ảnh'));
    await until(t, find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage));
    await tap(t, find.text('Lưu'));
    expect(vault.accounts.where((a) => a.icon?.startsWith('png:') ?? false), hasLength(1));
    await shot(t, '102-bieu-tuong-moi');

    Future<void> drop(String name, Uint8List bytes) async {
      t.widget<DropTarget>(find.byType(DropTarget)).onDragDone!(
          DropDoneDetails(files: [DropItemFile.fromData(bytes, name: name, path: '')], localPosition: Offset.zero, globalPosition: Offset.zero));
      await wait(t);
    }

    t.widget<DropTarget>(find.byType(DropTarget)).onDragEntered!(DropEventDetails(localPosition: Offset.zero, globalPosition: Offset.zero));
    await until(t, find.textContaining('Thả ảnh mã QR'));
    await shot(t, '103-tha-tep');
    await drop('ma.png', await qrPng(toOtpAuth(Account(issuer: 'Kho hàng', name: 'an', secret: base32Decode('MZXW6YTBOI2DKNRT')))));
    await until(t, find.text('Kho hàng'));
    await shot(t, '104-xem-lai');
    await tap(t, find.textContaining(RegExp(r'^Thêm')).hitTestable());
    await until(t, find.byType(DropTarget));
    for (var i = 0; i < 50 && vault.accounts.length < 7; i++) {
      await wait(t, 100);
    }
    expect(vault.accounts.map((a) => a.issuer), contains('Kho hàng'));

    searchRequests.value++;
    await wait(t);
    await t.enterText(find.byType(TextField).first, 'kho h');
    await wait(t);
    expect(find.byType(AccountCard), findsOneWidget);
  });

  testWidgets('nhiều ảnh một lượt, gõ là tìm, giữ nhãn qua lần khoá, chép mã từ lối tắt', (t) async {
    await start(t);
    await vault.create(password: 'mậtkhẩu1');
    await vault.add(sample);
    settings.hideBackupHint = true;
    await wait(t);

    Account shop(String name, String secret) => Account(issuer: name, name: 'an', secret: base32Decode(secret));
    final one = shop('Kho hàng', 'MZXW6YTBOI2DKNRT'), two = shop('Kế toán', 'MZXW6YTBOI2DKNRU');
    device.nextImages = [
      await qrPng(toOtpAuth(one)),
      await qrPng(toOtpAuth(two)),
      await qrPng(toOtpAuth(one)),
      img.encodePng(img.Image(width: 50, height: 50)),
    ];
    await tap(t, find.byType(FloatingActionButton));
    await tap(t, find.text('Chọn ảnh có mã QR'));
    await until(t, find.text('Kho hàng'));
    expect(find.text('Kế toán'), findsOneWidget);
    await shot(t, '110-nhieu-anh');
    await tap(t, find.textContaining(RegExp(r'^Thêm')).hitTestable());
    for (var i = 0; i < 50 && vault.accounts.length < 8; i++) {
      await wait(t, 100);
    }
    expect(vault.accounts, hasLength(8), reason: 'mã lặp lại chỉ lấy một');
    await until(t, find.byType(HomePage));
    await wait(t, 800);

    await t.sendKeyEvent(LogicalKeyboardKey.keyG, character: 'g');
    await wait(t);
    expect(t.widget<TextField>(find.byType(TextField).first).controller!.text, 'g');
    await t.enterText(find.byType(TextField).first, '');
    await wait(t);

    await tap(t, find.widgetWithText(ChoiceChip, 'Công việc'));
    final shown = find.byType(AccountCard).evaluate().length, id = vault.accounts.firstWhere((a) => a.issuer == 'GitHub').id;
    expect(shown, lessThan(8));
    await vault.lock();
    await until(t, find.text('Mở khoá'));

    // Bấm ở màn hình chính lúc đang khoá: phải mở khoá xong mới chép.
    Future<String?> clip() async => (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    await Clipboard.setData(const ClipboardData(text: 'chưa có mã'));
    links.add(Uri.parse('hitechcloud-2fa://copy/$id'));
    await wait(t);
    expect(await clip(), 'chưa có mã');
    await type(t, 'Mật khẩu', 'mậtkhẩu1');
    await tap(t, find.text('Mở khoá'));
    await until(t, find.byType(HomePage));
    for (var i = 0; i < 50 && await clip() == 'chưa có mã'; i++) {
      await wait(t, 100);
    }
    expect(await clip(), matches(RegExp(r'^\d{6}$')));
    await wait(t);
    expect(vault.accounts.firstWhere((a) => a.id == id).usageCount, 1);
    expect(find.byType(AccountCard).evaluate().length, shown, reason: 'vẫn ở nhãn đang chọn');
    links.add(Uri.parse('hitechcloud-2fa://copy/khong-co'));
    await wait(t);
    expect(t.takeException(), isNull);
  });

  testWidgets('kiểu danh sách, che mã, khung chi tiết, tìm nhanh và cài đặt hiển thị ở ba cỡ máy', (t) async {
    await start(t, size: const Size(360, 740));
    await vault.create();
    await vault.add([
      for (final (i, a) in sample.indexed) a.copyWith(pinned: i == 0, lastUsed: i < 3 ? DateTime.now().millisecondsSinceEpoch - i * 60000 : 0, usageCount: i < 3 ? 9 - i : 0),
      Account(issuer: 'Ngân hàng số', name: 'an.nguyen', secret: base32Decode('MFRGGZDFMZTWQ2LL'), tags: const ['Ngân hàng'], note: 'Gọi tổng đài nếu mất máy'),
      Account(issuer: 'Discord', name: 'an#1234', secret: base32Decode('MFRGGZDFMZTWQ2LM'), tags: const ['Cá nhân']),
    ]);
    await setTagStyle(vault, 'Công việc', (color: 0, icon: 1));
    await setTagStyle(vault, 'Ngân hàng', (color: 3, icon: 6));
    await setTagStyle(vault, 'Cá nhân', (color: 5, icon: 3));
    settings
      ..hideBackupHint = true
      ..brandColor = true;
    await wait(t);
    // Nhãn đang chọn được giữ lại từ phép thử trước, đúng như khi khoá rồi mở lại.
    await tap(t, find.widgetWithText(ChoiceChip, 'Tất cả'));
    await shot(t, 'gd-01-dien-thoai', fresh: true);
    settings
      ..layout = CardLayout.grid
      ..theme = ThemeMode.dark;
    await shot(t, 'gd-02-luoi-toi', fresh: true);
    settings
      ..layout = CardLayout.compact
      ..timerStyle = TimerStyle.bar;
    await shot(t, 'gd-03-gon-thanh-toi', fresh: true);
    await tap(t, find.byTooltip('Che mọi mã và tên'));
    settings.layout = CardLayout.normal;
    await shot(t, 'gd-04-che-toi', fresh: true);
    settings
      ..privacy = false
      ..timerStyle = TimerStyle.ring
      ..theme = ThemeMode.light;
    await wait(t);
    // Vuốt dở tay, thấy việc sắp làm.
    final g = await t.startGesture(t.getCenter(find.text('Google')));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(13, 0));
      await wait(t, 16);
    }
    await shot(t, 'gd-05-vuot', fresh: true);
    await g.moveBy(const Offset(-130, 0));
    await g.up();
    settings
      ..listGroup = ListGroup.tag
      ..highContrast = true;
    await wait(t);
    await shot(t, 'gd-06-nhom-tuong-phan', fresh: true);
    settings.highContrast = false;
    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Quản lý nhãn'));
    await tap(t, find.byTooltip('Màu và biểu tượng của nhãn').first);
    await shot(t, 'gd-07-mau-nhan');
    await t.tapAt(const Offset(180, 40));
    await wait(t);
    await tap(t, find.byType(BackButton));
    await tap(t, find.byTooltip('Trình đơn'));
    await tap(t, find.text('Cài đặt'));
    await shot(t, 'gd-08-cai-dat');
    await tap(t, find.widgetWithText(ChoiceChip, 'Hiển thị'));
    await shot(t, 'gd-09-hien-thi');
    await tap(t, find.byTooltip('Tự chọn màu'));
    await shot(t, 'gd-10-chon-mau');
    await tap(t, find.text('Xong'));
    settings.accent = Accent.ocean;
    await tap(t, find.widgetWithText(ChoiceChip, 'Danh sách và thẻ'));
    await shot(t, 'gd-11-xem-truoc', fresh: true);
    await tap(t, find.widgetWithText(ChoiceChip, 'Chạm, vuốt và chép'));
    await shot(t, 'gd-12-thao-tac');
    await tap(t, find.byType(BackButton));
    binding.platformDispatcher.textScaleFactorTestValue = 2;
    settings.layout = CardLayout.grid;
    await binding.setSurfaceSize(const Size(320, 640));
    await shot(t, 'gd-13-luoi-chu-gap-doi', fresh: true);
    binding.platformDispatcher.clearTextScaleFactorTestValue();

    // Máy tính bảng, dọc rồi ngang.
    await binding.setSurfaceSize(const Size(820, 1100));
    await shot(t, 'gd-20-may-tinh-bang', fresh: true);
    settings
      ..listGroup = ListGroup.none
      ..layout = CardLayout.normal
      ..theme = ThemeMode.dark;
    await binding.setSurfaceSize(const Size(1100, 800));
    await shot(t, 'gd-21-may-tinh-bang-ngang-toi', fresh: true);

    await binding.setSurfaceSize(const Size(1380, 860));
    await tap(t, find.text('Ngân hàng số'));
    await wait(t, 5000);
    await shot(t, 'gd-30-may-tinh-toi', fresh: true);
    settings.theme = ThemeMode.light;
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await wait(t, 200);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await shot(t, 'gd-31-may-tinh', fresh: true);
    final mouse = await t.createGesture(kind: ui.PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(t.getCenter(find.text('GitHub').first));
    await shot(t, 'gd-31b-re-chuot', fresh: true);
    await mouse.removePointer();
    settings.layout = CardLayout.grid;
    await shot(t, 'gd-32-may-tinh-luoi', fresh: true);
    await tap(t, find.byTooltip('Tìm nhanh (Ctrl+K)'));
    await t.enterText(find.byType(TextField).last, 'cloud');
    await shot(t, 'gd-33-tim-nhanh');
    await t.testTextInput.receiveAction(TextInputAction.go);
    await wait(t);
    expect(find.byType(Dialog), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('mọi ngôn ngữ hiện đủ, không tràn trên màn hình hẹp', (t) async {
    await start(t, size: const Size(340, 720));
    await vault.create();
    await vault.add(sample);
    for (final key in languageNames.keys) {
      settings.language = key;
      await wait(t);
      await shot(t, 'lang-$key');
      final context = t.element(find.byType(HomePage));
      for (final page in [const SettingsPage(), HealthPage(), SyncPage(), ExportPage(), ImportPage(), ActivityPage(), TagsPage(), EditPage(), DevicesPage(), PasswordPage(), const JoinSharesPage(), const BrowserPage(), const DirectoryPage(), const CheckPage(), LendPage(account: vault.accounts.first)]) {
        // Bỏ hiệu ứng chuyển trang và nhảy từng khung nhìn, cho kịp đi hết mọi ngôn ngữ.
        unawaited(Navigator.of(context).push(PageRouteBuilder<void>(transitionDuration: Duration.zero, reverseTransitionDuration: Duration.zero, pageBuilder: (_, _, _) => page)));
        await wait(t, 120);
        final p = t.state<ScrollableState>(find.descendant(of: find.byWidget(page), matching: find.byType(Scrollable)).first).position;
        while (p.pixels < p.maxScrollExtent) {
          p.jumpTo((p.pixels + p.viewportDimension).clamp(0, p.maxScrollExtent));
          await wait(t, 60);
        }
        Navigator.of(context).pop();
        await wait(t, 60);
      }
      expect(t.takeException(), isNull, reason: key);
    }
  });
}
