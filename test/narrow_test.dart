import 'dart:async';
import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/src/app.dart';
import 'package:hitechcloud_2fa/src/data/activity.dart';
import 'package:hitechcloud_2fa/src/data/backup.dart';
import 'package:hitechcloud_2fa/src/data/settings.dart';
import 'package:hitechcloud_2fa/src/data/vault.dart';
import 'package:hitechcloud_2fa/src/ui/account_card.dart';
import 'package:hitechcloud_2fa/src/ui/account_menu.dart';
import 'package:hitechcloud_2fa/src/ui/activity_page.dart';
import 'package:hitechcloud_2fa/src/ui/add_flow.dart';
import 'package:hitechcloud_2fa/src/ui/backup_page.dart';
import 'package:hitechcloud_2fa/src/ui/key_tools_page.dart';
import 'package:hitechcloud_2fa/src/ui/kit_page.dart';
import 'package:hitechcloud_2fa/src/ui/password_check_page.dart';
import 'package:hitechcloud_2fa/src/ui/stats_page.dart';
import 'package:hitechcloud_2fa/src/ui/sync_details_page.dart';
import 'package:hitechcloud_2fa/src/ui/browser_page.dart';
import 'package:hitechcloud_2fa/src/ui/check_page.dart';
import 'package:hitechcloud_2fa/src/ui/code_page.dart';
import 'package:hitechcloud_2fa/src/ui/common.dart';
import 'package:hitechcloud_2fa/src/ui/devices_page.dart';
import 'package:hitechcloud_2fa/src/ui/directory_page.dart';
import 'package:hitechcloud_2fa/src/ui/edit_page.dart';
import 'package:hitechcloud_2fa/src/ui/export_page.dart';
import 'package:hitechcloud_2fa/src/ui/health_page.dart';
import 'package:hitechcloud_2fa/src/ui/hidden_page.dart';
import 'package:hitechcloud_2fa/src/ui/history_page.dart';
import 'package:hitechcloud_2fa/src/ui/import_page.dart';
import 'package:hitechcloud_2fa/src/ui/lend_page.dart';
import 'package:hitechcloud_2fa/src/ui/password_page.dart';
import 'package:hitechcloud_2fa/src/ui/recovery_page.dart';
import 'package:hitechcloud_2fa/src/ui/reorder_page.dart';
import 'package:hitechcloud_2fa/src/ui/review_page.dart';
import 'package:hitechcloud_2fa/src/ui/settings_page.dart';
import 'package:hitechcloud_2fa/src/ui/shares_page.dart';
import 'package:hitechcloud_2fa/src/ui/sync_page.dart';
import 'package:hitechcloud_2fa/src/ui/tags_page.dart';
import 'package:hitechcloud_2fa/src/ui/trash_page.dart';

import 'fake_device.dart';

/// Mọi trang và hộp thoại ở màn hình hẹp nhất còn hỗ trợ, chữ to gấp đôi, tên dài: không được tràn hay cắt, và nút nào
/// cũng phải có tên cho trình đọc màn hình.
void main() {
  setUpAll(() async {
    // Phông mặc định của kiểm thử có mọi chữ rộng bằng nhau, đo ra sai hết.
    final loader = FontLoader('BeVietnamPro');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(File('assets/fonts/BeVietnamPro-$w.ttf').readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/package_info'),
        (_) async => {'appName': '', 'packageName': '', 'version': '1.0.0', 'buildNumber': '1', 'buildSignature': ''});
  });

  for (final language in ['vi', 'de', 'ru']) {
    testWidgets('320 điểm, chữ 200 %: $language', (t) async {
      t.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final semantics = t.ensureSemantics();

      final dir = Directory.systemTemp.createTempSync('htc2fa');
      final device = FakeDevice(dir);
      late final Vault vault;
      late final Settings settings;
      const long = 'Công ty Trách nhiệm hữu hạn Dịch vụ Điện toán';
      Account acc(String issuer, int seed, {String name = 'nguyen.van.an.rat.dai@congty-cua-toi.example.com', OtpType type = OtpType.totp}) => Account(
          issuer: issuer, name: name, type: type, digits: 8, note: 'Ghi chú khá dài để xem có bị tràn hay không',
          tags: const ['Công việc hằng ngày của phòng kỹ thuật', 'Cá nhân'],
          secret: Uint8List.fromList([seed, 2, 3, 4, 5, 6, 7, 8]));
      await t.runAsync(() async {
        settings = await Settings.load(dir)..language = language;
        vault = Vault(device, dir);
        await vault.init();
        await vault.create();
        await vault.add([
          acc(long, 1).copyWith(pinned: true, recovery: [for (var i = 0; i < 4; i++) RecoveryCode('abcd-efgh-ijkl-mnop-$i-qrstu-vwxyz', used: i == 1)]),
          acc('GitHub', 2, type: OtpType.hotp),
          acc('GitHub cũ', 2, type: OtpType.hotp),
          acc('', 4, name: ''),
          acc('$long ẩn', 5).copyWith(hidden: true),
          acc('$long bỏ', 6),
        ]);
        await vault.moveToTrash([vault.accounts.last]);
        await vault.setLocal(BackupService.passwordKey, 'mật khẩu sao lưu');
        for (final e in Event.values) {
          await vault.record(e, 3);
        }
      });
      final first = vault.accounts.first;

      final problems = <String>[];
      var where = '';
      final before = FlutterError.onError;
      FlutterError.onError = (d) {
        final at = RegExp(r'file:///\S+/lib/(\S+)').firstMatch('$d')?[1];
        problems.add('$where: ${d.exceptionAsString().split('\n').first} ($at)');
        before?.call(d);
      };

      Future<void> settle([int rounds = 5]) async {
        for (var i = 0; i < rounds; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
          await t.pump(const Duration(milliseconds: 150));
        }
        t.takeException(); // Đã ghi vào [problems].
      }

      /// Chờ một việc của kho. Không bọc trong runAsync được, vì việc ghi trước đó có thể đã xếp hàng ở phía giờ giả.
      Future<void> finish(Future<void> work) async {
        var done = false;
        unawaited(work.whenComplete(() => done = true));
        for (var i = 0; i < 600 && !done; i++) {
          await settle(1);
        }
        expect(done, isTrue);
      }

      /// Cuộn hết trang để phần dưới cũng được dựng, và soát tên nút ở từng khúc.
      Future<void> inspect(String name) async {
        where = name;
        await settle();
        for (var i = 0; i < 12; i++) {
          final r = await labeledTapTargetGuideline.evaluate(t);
          if (!r.passed) problems.add('$name: ${r.reason}');
          final scroll = find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical).hitTestable();
          if (scroll.evaluate().isEmpty) break;
          final position = t.state<ScrollableState>(scroll.last).position;
          if (position.pixels >= position.maxScrollExtent) break;
          position.jumpTo((position.pixels + 400).clamp(0, position.maxScrollExtent));
          await t.pump(const Duration(milliseconds: 100));
        }
        for (final s in t.stateList<ScrollableState>(find.byType(Scrollable))) {
          if (s.position.pixels > 0) s.position.jumpTo(0);
        }
        await settle(1);
      }

      try {
        final app = AuthenticatorApp(device: device, vault: vault, settings: settings);
        await t.pumpWidget(app);
        BuildContext home() => t.element(find.byType(Scaffold).first);
        NavigatorState navigator() => t.state<NavigatorState>(find.byType(Navigator).first);
        Future<void> bottom() async {
          final list = t.state<ScrollableState>(find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first).position;
          list.jumpTo(list.maxScrollExtent);
          await settle();
        }

        Future<void> visit(String name, void Function(BuildContext c) open) async {
          where = name;
          open(home());
          await inspect(name);
          navigator().popUntil((r) => r.isFirst);
          await settle();
        }

        await inspect('danh sách');
        settings.compact = true;
        await inspect('danh sách gọn');
        settings.layout = CardLayout.grid;
        await inspect('danh sách lưới');
        settings
          ..layout = CardLayout.normal
          ..codeSize = 140
          ..listGroup = ListGroup.tag;
        await inspect('danh sách theo nhãn, mã to');
        await visit('ngăn kéo', (c) => t.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer());
        t.state<ScaffoldState>(find.byType(Scaffold).first).closeDrawer();
        await settle();
        await visit('bảng thêm', (c) => unawaited(showAddSheet(c)));
        await visit('bảng tài khoản', (c) => unawaited(showAccountMenu(c, first, onSelect: () {})));
        await visit('mã QR', (c) => unawaited(showAccountQr(c, first)));
        await visit('hỏi chữ', (c) => unawaited(askText(c, title: long, label: long, body: '$long $long $long $long $long $long', help: long)));
        await visit('hỏi mật khẩu', (c) => unawaited(askPassword(c, title: long, body: '$long $long $long', create: true)));
        await visit('xác nhận', (c) => unawaited(confirm(c, title: long, body: '$long $long $long $long $long', action: long)));
        await visit('gửi mã cho trình duyệt', (c) => unawaited(askToSend(c, long, first, 'dang-nhap.trang-web-rat-dai.example.com')));
        for (final (name, page) in <(String, Widget)>[
          ('nhật ký', const ActivityPage()), ('trình duyệt', const BrowserPage()), ('đối chiếu mã', const CheckPage()), //
          ('mã to', CodePage(id: first.id)), ('mã to HOTP', CodePage(id: vault.accounts[1].id)),
          ('thiết bị', const DevicesPage()), ('danh bạ', const DirectoryPage()), ('thêm', const EditPage()), ('sửa', EditPage(account: first)),
          ('xuất', const ExportPage()), ('chuyển QR', const TransferPage()), ('sức khoẻ', const HealthPage()), ('mục ẩn', const HiddenPage()),
          ('bản cũ', const HistoryPage()), ('nhập', const ImportPage()), ('cho mượn', LendPage(account: first)), ('tạo mật khẩu', const PasswordPage()),
          ('mã dự phòng', RecoveryPage(id: first.id)), ('sắp xếp', const ReorderPage()),
          ('xem lại', ReviewPage(accounts: [first, acc(long, 9)], source: long, errors: const [long, long])),
          ('cài đặt', const SettingsPage()), ('chia mật khẩu', const SharesPage()), ('ghép mảnh', const JoinSharesPage()), ('đồng bộ', const SyncPage()),
          ('nhãn', const TagsPage()), ('thùng rác', const TrashPage()), //
          ('tuỳ chọn sao lưu', const BackupOptionsPage()), ('công cụ khoá', const KeyToolsPage()), ('phiếu khẩn cấp', const KitPage()),
          ('kiểm tra mật khẩu', const PasswordCheckPage()), ('thống kê', const StatsPage()), ('chi tiết đồng bộ', const SyncDetailsPage()),
        ]) {
          await visit(name, (c) => unawaited(c.push<void>(page)));
        }
        unawaited(home().push<void>(const SharesPage()));
        await settle();
        await bottom();
        await t.tap(find.byWidgetPredicate((w) => w is FilledButton).last);
        await inspect('các mảnh đã chia');
        navigator().popUntil((r) => r.isFirst);
        await settle();
        unawaited(home().push<void>(const PasswordPage()));
        await settle();
        await t.dragUntilVisible(find.byType(Slider), find.byType(ListView).last, const Offset(0, -150));
        t.widget<Slider>(find.byType(Slider).first).onChanged!(64);
        await inspect('mật khẩu 64 chữ');
        navigator().popUntil((r) => r.isFirst);
        await settle();
        where = 'chọn nhiều';
        settings.listGroup = ListGroup.none;
        await settle();
        t.widget<AccountCard>(find.byType(AccountCard).first).onPick();
        await inspect('chọn nhiều');

        await finish(vault.setLock(password: 'mậtkhẩu1', deviceAuth: true));
        device.authResult = false;
        await finish(vault.lock());
        await inspect('khoá');
        await finish(vault.wipe());
        await inspect('chào');
        File('${dir.path}/vault.json').writeAsStringSync('hỏng');
        await finish(vault.init());
        await inspect('kho hỏng');

        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(minutes: 1));
        await settle();
      } finally {
        FlutterError.onError = before;
      }
      semantics.dispose();
      await t.runAsync(() async => dir.deleteSync(recursive: true));
      expect(problems.toSet().join('\n'), isEmpty);
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
