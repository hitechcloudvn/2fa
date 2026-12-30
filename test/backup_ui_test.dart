import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/l10n/app_localizations.dart';
import 'package:hitechcloud_2fa/src/data/activity.dart';
import 'package:hitechcloud_2fa/src/data/backup.dart';
import 'package:hitechcloud_2fa/src/data/browser.dart';
import 'package:hitechcloud_2fa/src/data/settings.dart';
import 'package:hitechcloud_2fa/src/data/sync.dart';
import 'package:hitechcloud_2fa/src/data/vault.dart';
import 'package:hitechcloud_2fa/src/ui/activity_page.dart';
import 'package:hitechcloud_2fa/src/ui/backup_page.dart';
import 'package:hitechcloud_2fa/src/ui/common.dart';
import 'package:hitechcloud_2fa/src/ui/export_page.dart';
import 'package:hitechcloud_2fa/src/ui/history_page.dart';
import 'package:hitechcloud_2fa/src/ui/import_page.dart';
import 'package:hitechcloud_2fa/src/ui/kit_page.dart';
import 'package:hitechcloud_2fa/src/ui/sync_details_page.dart';
import 'package:hitechcloud_2fa/src/ui/sync_page.dart';

import 'fake_device.dart';

const pw = 'ngựa-xanh-pin-đúng';
Account acc(String issuer, int seed, {List<String> tags = const [], OtpType type = OtpType.totp}) =>
    Account(issuer: issuer, name: 'an@vidu.vn', tags: tags, type: type, secret: Uint8List.fromList([seed, 2, 3, 4, 5, 6, 7, 8, 9, 10]));

/// Dịch vụ thật trên thư mục tạm, chỉ thiết bị là giả.
class Rig {
  Rig(this.dir, this.device, this.vault, this.settings)
      : sync = SyncService(vault),
        backup = BackupService(vault, settings),
        browser = BrowserService(vault, settings);
  final Directory dir;
  final FakeDevice device;
  final Vault vault;
  final Settings settings;
  final SyncService sync;
  final BackupService backup;
  final BrowserService browser;

  static Future<Rig> create() async {
    final dir = Directory.systemTemp.createTempSync('htc2fa'), device = FakeDevice(dir), vault = Vault(device, dir);
    await vault.init();
    await vault.create();
    await vault.add([acc('GitHub', 1, tags: ['Công việc']), acc('Ngân hàng rất dài tên dài', 2, type: OtpType.hotp), acc('Zalo', 3)]);
    return Rig(dir, device, vault, await Settings.load(dir));
  }

  void close() {
    sync.dispose();
    backup.dispose();
    browser.dispose();
    dir.deleteSync(recursive: true);
  }

  Widget app(Widget page, {String lang = 'vi', double scale = 1}) => Services(
        vault: vault,
        settings: settings,
        sync: sync,
        backup: backup,
        browser: browser,
        device: device,
        child: MaterialApp(
          locale: Locale(lang),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
          home: page,
        ),
      );
}

void main() {
  /// Mở trang, cho các việc đọc ghi thật chạy xong rồi vẽ lại.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  /// Chờ việc tính khoá, vốn lâu hơn.
  Future<void> until(WidgetTester t, bool Function() ok) async {
    for (var i = 0; i < 100 && !ok(); i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 300));
    }
    expect(ok(), isTrue);
  }

  Future<Rig> rig(WidgetTester t, {Size size = const Size(420, 1600)}) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = (await t.runAsync(Rig.create))!;
    addTearDown(r.close);
    return r;
  }

  testWidgets('mọi trang vừa màn hình 320 px với chữ 200 %', (t) async {
    final r = await rig(t, size: const Size(320, 640));
    await t.runAsync(() async {
      final cloud = Directory('${r.dir.path}/cloud')..createSync();
      await r.sync.connect({'provider': 'folder', 'path': cloud.path}, pw);
      await r.backup.run();
      cloud.deleteSync(recursive: true);
      await r.sync.run();
      for (final e in Event.values) {
        await r.vault.record(e, 3);
      }
      await r.vault.updateAll([r.vault.accounts.first.copyWith(issuer: 'Đổi tên', tags: ['khác'])]);
    });
    r.settings.passwordKnown = 1;
    final saved = [for (final (i, a) in r.vault.accounts.indexed) i == 0 ? a.copyWith(updatedAt: 1, issuer: 'GitHub') : a, acc('Cũ', 9)];
    for (final lang in ['vi', 'de', 'ru', 'ja', 'th']) {
      for (final page in [
        const ExportPage(), const PickPage(null), const HistoryPage(), const BackupOptionsPage(), const KitPage(), const SyncPage(), const SyncDetailsPage(),
        const ActivityPage(), const ImportPage(), ComparePage(saved), const Scaffold(body: SingleChildScrollView(child: ReminderCard())),
      ]) {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(r.app(page, lang: lang, scale: 2));
        await settle(t);
        expect(t.takeException(), isNull, reason: '$lang ${page.runtimeType}');
        final list = find.byType(ListView);
        for (var i = 0; i < 8 && list.evaluate().isNotEmpty; i++) {
          await t.drag(list.first, const Offset(0, -500));
          await t.pump();
          expect(t.takeException(), isNull, reason: '$lang ${page.runtimeType}, cuộn xuống');
        }
      }
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('xuất: chỉ mục đã chọn, báo mục không đọc được, tệp có mật khẩu', (t) async {
    final r = await rig(t);
    await t.pumpWidget(r.app(const ExportPage()));
    await t.tap(find.text('Tài khoản cần xuất'));
    await t.pumpAndSettle();
    await t.tap(find.text('Zalo'));
    await t.pumpAndSettle();
    await t.tap(find.text('Đã chọn 2'));
    await t.pumpAndSettle();
    expect(find.text('2/3'), findsOneWidget);
    await t.tap(find.text('Bitwarden'));
    await t.pumpAndSettle();
    expect(find.textContaining('Ngân hàng'), findsOneWidget, reason: 'Bitwarden không có HOTP');
    await t.tap(find.text('Xuất phần còn lại'));
    await t.pumpAndSettle();
    await t.tap(find.text('Có mật khẩu'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, pw);
    await t.enterText(find.byType(TextField).last, pw);
    await t.tap(find.text('Đồng ý'));
    await until(t, () => r.device.saved.isNotEmpty);
    final back = (await t.runAsync(() => importBytes(r.device.saved['bitwarden-export.json']!, password: pw)))!;
    expect([for (final a in back.accounts) a.issuer], ['GitHub']);
    await settle(t);
    expect(r.vault.activity.first.$2, Event.exported);
    expect(r.settings.lastExport, 0, reason: 'tệp một phần không thay được bản sao đầy đủ');
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('nhập bản sao lưu của mình: xem so sánh trước, chỉ khôi phục mục đã chọn', (t) async {
    final r = await rig(t);
    late final Uint8List file;
    await t.runAsync(() async {
      file = await r.backup.encrypt(pw);
      await r.vault.updateAll([r.vault.accounts.first.copyWith(issuer: 'GitHub mới')]);
      await r.vault.deleteForever(r.vault.accounts.skip(1).toList());
    });
    r.device.nextFiles = [('a.htc2fa', file)];
    await t.pumpWidget(r.app(const ImportPage()));
    await t.tap(find.text('Chọn tệp để nhập'));
    await until(t, () => find.byType(TextField).evaluate().isNotEmpty);
    await t.enterText(find.byType(TextField), pw);
    await t.tap(find.text('Đồng ý'));
    await until(t, () => find.byType(ComparePage).evaluate().isNotEmpty);
    await t.pumpAndSettle();
    expect(r.vault.accounts, hasLength(1), reason: 'chưa bấm thì chưa đổi gì');
    expect(find.textContaining('Khác: Dịch vụ'), findsOneWidget);
    await t.tap(find.text('Zalo'));
    await t.pump();
    await t.tap(find.text('Khôi phục 1 mục'));
    await settle(t);
    expect({for (final a in r.vault.accounts) a.issuer}, {'GitHub mới', 'Ngân hàng rất dài tên dài'});
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('nhập nhiều tệp một lượt: tệp hỏng được nêu tên, tệp tốt vẫn vào', (t) async {
    final r = await rig(t);
    Uint8List uri(String name) => utf8.encode('otpauth://totp/$name:an?issuer=$name&secret=JBSWY3DPEHPK3PX${name[0]}');
    r.device.nextFiles = [('một.txt', uri('AAA')), ('hỏng.txt', utf8.encode('không phải tệp 2FA')), ('hai.txt', uri('BBB'))];
    await t.pumpWidget(r.app(const ImportPage()));
    await t.tap(find.text('Chọn tệp để nhập'));
    await settle(t);
    expect([find.text('AAA'), find.text('BBB'), find.textContaining('hỏng.txt')], everyElement(findsOneWidget));
    expect(r.vault.accounts, hasLength(3));
    await t.tap(find.text('Thêm 2 tài khoản'));
    await settle(t);
    expect(r.vault.accounts, hasLength(5));
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('thử mật khẩu sao lưu: sai thì báo, đúng thì thôi nhắc, dò quá năm lần thì dừng', (t) async {
    final r = await rig(t);
    await t.runAsync(() => r.vault.setLocal(BackupService.passwordKey, pw));
    r.settings.passwordKnown = 1;
    await t.pumpWidget(r.app(const Scaffold(body: ReminderCard())));
    Future<void> type(String s) async {
      await t.enterText(find.byType(TextField), s);
      await t.tap(find.text('Đồng ý'));
      await t.pumpAndSettle();
    }

    await t.tap(find.text('Thử ngay'));
    await t.pumpAndSettle();
    await type('sai');
    expect(find.text('Sai mật khẩu'), findsOneWidget);
    await type(pw);
    expect(r.backup.reminder, isNull);
    r.settings.passwordKnown = 1;
    await t.pumpAndSettle(const Duration(seconds: 5));
    await t.tap(find.text('Thử ngay'));
    await t.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await type('sai $i');
    }
    await type(pw);
    expect(find.byType(TextField), findsOneWidget, reason: 'hết lượt thì đúng cũng không cho biết');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('phiếu khẩn cấp không có mật khẩu; lọc và lưu nhật ký', (t) async {
    final r = await rig(t);
    await t.runAsync(() async {
      await r.vault.setLocal(BackupService.passwordKey, pw);
      await r.vault.record(Event.imported, 2);
      await r.vault.record(Event.qrShown, 'Zalo');
    });
    await t.pumpWidget(r.app(const KitPage()));
    await t.tap(find.text('Lưu trang để in'));
    await settle(t);
    final html = utf8.decode(r.device.saved['hitechcloud-2fa-kit.html']!);
    expect(html, allOf(contains('Zalo'), contains('backups'), isNot(contains(pw)), isNot(contains('otpauth'))));
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(r.app(const ActivityPage()));
    await t.tap(find.text('Đưa mã ra ngoài'));
    await t.pump();
    expect(find.text('Nhập 2 tài khoản'), findsNothing);
    await t.tap(find.byIcon(Icons.save_alt));
    await settle(t);
    final csv = utf8.decode(r.device.saved['hitechcloud-2fa-log.csv']!);
    expect(csv, allOf(contains('qrShown'), contains('kit'), isNot(contains('imported'))));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('sửa máy chủ: để trống mật khẩu thì giữ cũ, máy chủ mới hỏng thì không đổi gì', (t) async {
    final r = await rig(t), files = <String, List<int>>{};
    HttpOverrides.global = null;
    final server = (await t.runAsync(() => HttpServer.bind(InternetAddress.loopbackIPv4, 0)))!;
    addTearDown(() => server.close(force: true));
    await t.runAsync(() async => server.listen((q) async {
      final path = q.uri.path, body = await q.fold(<int>[], (a, b) => a..addAll(b));
      final ok = q.headers.value('authorization') == 'Basic ${base64.encode(utf8.encode('an:bí mật'))}' && !path.startsWith('/cam');
      if (ok && q.method == 'PUT') files[path] = body;
      q.response.statusCode = !ok ? 401 : (q.method == 'GET' && files[path] == null ? 404 : 200);
      if (ok && q.method == 'GET' && files[path] != null) q.response.add(files[path]!);
      await q.response.close();
    }));
    final base = 'http://127.0.0.1:${server.port}';
    await t.runAsync(() => r.sync.connect({'provider': 'webdav', 'url': '$base/cu', 'user': 'an', 'password': 'bí mật'}, pw));
    await t.pumpWidget(r.app(const SyncDetailsPage()));
    Future<void> edit(String url) async {
      await t.tap(find.text('Sửa thông tin máy chủ'));
      await settle(t);
      expect(find.text('bí mật'), findsNothing);
      await t.enterText(find.byType(TextFormField).first, url);
      await t.tap(find.text('Lưu'));
      await settle(t);
      await settle(t);
    }

    await edit('$base/cam');
    expect([r.sync.config!['url'], r.sync.config!['password']], ['$base/cu', 'bí mật']);
    await t.pump(const Duration(seconds: 5));
    await edit('$base/moi');
    await until(t, () => r.vault.activity.isNotEmpty);
    expect([r.sync.config!['url'], r.sync.config!['password'], files.keys], ['$base/moi', 'bí mật', contains('/moi/$remoteFileName')]);
    expect(r.vault.activity.first.$2, Event.syncEdited);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });
}
