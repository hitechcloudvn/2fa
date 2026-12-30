import 'dart:async';
import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/l10n/app_localizations.dart';
import 'package:hitechcloud_2fa/src/data/activity.dart';
import 'package:hitechcloud_2fa/src/data/backup.dart';
import 'package:hitechcloud_2fa/src/data/browser.dart';
import 'package:hitechcloud_2fa/src/data/print_sheet.dart';
import 'package:hitechcloud_2fa/src/data/settings.dart';
import 'package:hitechcloud_2fa/src/data/sync.dart';
import 'package:hitechcloud_2fa/src/data/usage.dart';
import 'package:hitechcloud_2fa/src/data/vault.dart';
import 'package:hitechcloud_2fa/src/ui/common.dart';
import 'package:hitechcloud_2fa/src/ui/directory_page.dart';
import 'package:hitechcloud_2fa/src/ui/edit_page.dart';
import 'package:hitechcloud_2fa/src/ui/health_page.dart';
import 'package:hitechcloud_2fa/src/ui/icon_picker.dart';
import 'package:hitechcloud_2fa/src/ui/key_tools_page.dart';
import 'package:hitechcloud_2fa/src/ui/password_check_page.dart';
import 'package:hitechcloud_2fa/src/ui/password_page.dart';
import 'package:hitechcloud_2fa/src/ui/recovery_page.dart';
import 'package:hitechcloud_2fa/src/ui/service_icon.dart';
import 'package:hitechcloud_2fa/src/ui/stats_page.dart';
import 'package:hitechcloud_2fa/src/ui/theme.dart';
import 'package:hitechcloud_2fa/src/ui/trash_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fake_device.dart';

Uint8List key([int seed = 1, int length = 20]) => Uint8List.fromList([for (var i = 0; i < length; i++) seed + i]);

Account acc(String issuer, {int seed = 1, String name = 'an@example.com', int keyLength = 20}) =>
    Account(issuer: issuer, name: name, secret: key(seed, keyLength));

void main() {
  late Directory dir;
  late FakeDevice device;
  late Vault vault;
  late Settings settings;
  late AppLocalizations l;
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('htc2fa');
    device = FakeDevice(dir);
    vault = Vault(device, dir);
    await vault.init();
    await vault.create();
    settings = await Settings.load(dir);
    l = await AppLocalizations.delegate.load(const Locale('vi'));
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Widget app(Widget page, {Locale locale = const Locale('vi'), Brightness brightness = Brightness.light, double text = 1}) => Services(
        vault: vault,
        settings: settings,
        sync: SyncService(vault),
        backup: BackupService(vault, settings),
        browser: BrowserService(vault, settings),
        device: device,
        child: MaterialApp(
          theme: buildTheme(brightness),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)), child: child!),
          home: page,
        ),
      );

  /// Ghi kho là đọc ghi tệp thật, nên phải chờ ngoài đồng hồ giả của kiểm thử giao diện.
  Future<void> settle(WidgetTester t) async {
    var saved = false;
    unawaited(vault.saved.then((_) => saved = true));
    // Đĩa chậm thì chờ thêm, nhưng vẫn phải vẽ: kho ghi trong cùng luồng với đồng hồ giả.
    for (var i = 0, after = 0; after < 12 && i < 400; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await t.pump(const Duration(milliseconds: 100));
      if (saved) after++;
    }
  }

  /// Màn hình thật cao để cả trang được dựng, vì danh sách chỉ dựng phần đang nhìn thấy.
  Future<void> open(WidgetTester t, Widget page) async {
    t.view
      ..physicalSize = const Size(900, 4000)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(page));
    await settle(t);
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(f);
    await settle(t);
  }

  group('biểu tượng', () {
    test('trên 300 dịch vụ, khoá cũ còn đủ, tên gọi khác đều trỏ tới dịch vụ có thật', () {
      expect(serviceIcons.length, greaterThan(300));
      // Khoá đã nằm trong kho của người dùng từ các bản trước.
      const old = [
        'google', 'github', 'gitlab', 'facebook', 'instagram', 'twitter', 'discord', 'steam', 'dropbox', 'bitwarden', 'proton', //
        'cloudflare', 'digitalocean', 'docker', 'npm', 'pypi', 'paypal', 'stripe', 'binance', 'coinbase', 'okx', 'kucoin', 'reddit',
        'twitch', 'telegram', 'whatsapp', 'zalo', 'tiktok', 'snapchat', 'pinterest', 'apple', 'atlassian', 'bitbucket', 'trello',
        'wordpress', 'shopify', 'notion', 'figma', 'zoom', 'okta', 'auth0', 'epicgames', 'playstation', 'ubisoft', 'roblox',
        'riotgames', 'namecheap', 'godaddy', 'ovh', 'hetzner', 'vultr', 'netflix', 'tailscale', 'nextcloud', 'synology', 'mega',
        'evernote', 'zoho', 'hubspot', 'mailchimp', 'wise', 'revolut', 'vercel', 'netlify', 'mongodb', 'cisco', 'lastpass', 'nordvpn',
        'anthropic', 'claude', 'huawei', 'xiaomi', 'samsung', 'wechat', 'alipay', 'sentry', 'grafana', 'proxmox', 'cpanel', 'plesk',
      ];
      expect(old.where((k) => !serviceIcons.containsKey(k)), isEmpty);
      expect(serviceAliases.values.where((k) => !serviceIcons.containsKey(k)), isEmpty);
      expect(serviceAliases.keys.where(serviceIcons.containsKey), isEmpty);
      for (final MapEntry(:key, value: m) in serviceIcons.entries) {
        expect(RegExp(r'^[a-z0-9]+$').hasMatch(key), isTrue, reason: key);
        expect(m.icon == null, m.text != null, reason: key);
      }
    });

    test('nhận đúng tên, tên miền, tên kèm từ phụ', () {
      const cases = {
        'GitHub': 'github',
        'GitHub Inc.': 'github',
        'Apple ID': 'apple',
        'Tài khoản Google': 'google',
        'sso.godaddy.com': 'godaddy',
        'vietcombank.com.vn': 'vietcombank',
        'Ngân hàng Vietcombank': 'vietcombank',
        'Notion (nhóm An)': 'notion',
        'Zalo': 'zalo',
      };
      for (final MapEntry(:key, :value) in cases.entries) {
        expect(guessIcon(key), value, reason: key);
      }
    });

    test('không nhận nhầm từ thường gặp nằm trong tên khác', () {
      for (final name in ['Apple Tree Cafe', 'Space X', 'Kênh Medium Rare', 'Make up shop', 'Online banking', 'Mạng nội bộ', 'Pineapple', 'Grab bag', '', '...']) {
        expect(guessIcon(name), isNull, reason: name);
      }
    });

    test('màu hãng luôn đọc được trên cả nền sáng và nền tối', () {
      for (final b in Brightness.values) {
        final surface = buildTheme(b).colorScheme.surfaceContainerLow;
        for (final MapEntry(:key, value: m) in serviceIcons.entries) {
          if (m.icon != null) expect(contrast(readableInk(m.color, surface), surface), greaterThan(3), reason: '$key $b');
        }
      }
      for (final MapEntry(:key, value: m) in serviceIcons.entries) {
        if (m.text != null) expect(contrast(Colors.white, m.color), greaterThan(3), reason: key);
      }
      for (final c in letterPalette) {
        expect(contrast(Colors.white, c), greaterThan(4.5));
      }
    });

    test('hai chữ đại diện', () {
      expect([for (final n in ['Mạng nội bộ', 'Máy chủ', 'gitea', 'x', '', '  ']) iconLetters(n)], ['MN', 'MC', 'Gi', 'X', '?', '?']);
    });

    testWidgets('bộ chọn tìm được theo tên, lọc theo loại, nhớ cái vừa chọn', (t) async {
      await open(t, const Scaffold(body: IconPicker('Lab')));
      await t.enterText(find.byType(TextField), 'vietcom');
      await settle(t);
      expect(find.byType(ServiceIcon), findsOneWidget);
      await tap(t, find.byType(ServiceIcon));
      expect(vault.recentIcons, ['vietcombank']);
    });
  });

  group('danh bạ', () {
    testWidgets('lọc theo loại, chỉ hiện nơi chưa có', (t) async {
      await t.runAsync(() => vault.add([acc('GitHub')]));
      await open(t, const DirectoryPage());
      await t.enterText(find.byType(TextField), 'git');
      await settle(t);
      expect(find.text('GitHub'), findsOneWidget);
      await tap(t, find.text(l.ctDirMissing));
      expect(find.text('GitHub'), findsNothing);
      expect(find.text('GitLab'), findsOneWidget);
    });
  });

  group('sửa tài khoản', () {
    final full = acc('GitHub').copyWith(hidden: true, recovery: const [RecoveryCode('aaaa-1111')]);

    testWidgets('đổi tên không làm mất mã dự phòng và trạng thái ẩn', (t) async {
      await t.runAsync(() => vault.add([full]));
      await open(t, EditPage(account: vault.accounts.single));
      await t.enterText(find.byType(TextFormField).first, 'GitHub mới');
      await tap(t, find.byType(TextButton).first);
      final a = vault.accounts.single;
      expect([a.issuer, a.hidden, a.recovery.single.code], ['GitHub mới', true, 'aaaa-1111']);
      expect(vault.trash, isEmpty);
    });

    test('đổi khoá thì bản cũ vào thùng rác và lấy lại được', () async {
      await vault.add([full]);
      final before = vault.accounts.single;
      await vault.replaceKey(before, before.copyWith(secret: key(9), digits: 8));
      expect([vault.accounts.single.id, vault.accounts.single.digits], [before.id, 8]);
      expect(vault.trash.single.secret, before.secret);
      expect(vault.trash.single.id, isNot(before.id));
      await vault.restoreFromTrash(vault.trash);
      expect(vault.accounts.length, 2);
    });

    testWidgets('gõ mã của ứng dụng kia thì dò ra 8 chữ số, bấm là áp dụng', (t) async {
      await open(t, const EditPage());
      final fields = find.byType(TextFormField), a = acc('Lab');
      await t.enterText(fields.at(0), 'Lab');
      await t.enterText(fields.at(2), base32Encode(a.secret));
      await settle(t);
      final other = find.widgetWithText(TextField, l.ctTestLabel);
      await t.ensureVisible(other);
      await t.enterText(other, generateCode(a.copyWith(digits: 8), DateTime.now()));
      await settle(t);
      await tap(t, find.text(l.ctTestApply));
      expect(find.text(l.ctTestOk), findsOneWidget);
      await tap(t, find.byType(TextButton).first);
      expect(vault.accounts.single.digits, 8);
    });
  });

  group('mật khẩu', () {
    testWidgets('chỉ hỏi mạng khi bấm, và chỉ gửi 5 ký tự của bản băm', (t) async {
      final asked = <Uri>[];
      final client = MockClient((r) async {
        asked.add(r.url);
        // SHA-1 của "password" là 5BAA61E4C9B93F3F0682250B6CF8331B7EE68FD8.
        return http.Response('0000000000000000000000000000000000A:3\r\n1E4C9B93F3F0682250B6CF8331B7EE68FD8:52\r\n', 200);
      });
      await open(t, PasswordCheckPage(client: client));
      await t.enterText(find.byType(TextField), 'password');
      await settle(t);
      expect(asked, isEmpty);
      expect(find.text(l.weak), findsOneWidget);
      await tap(t, find.text(l.ctLeakAsk));
      expect(asked.single.toString(), 'https://api.pwnedpasswords.com/range/5BAA6');
      expect(find.textContaining('52'), findsOneWidget);
      // Sửa mật khẩu thì kết quả cũ biến mất.
      await t.enterText(find.byType(TextField), 'password khác');
      await settle(t);
      expect(find.textContaining('52'), findsNothing);
    });
  });

  group('xem và tạo mã QR', () {
    testWidgets('xem nội dung mà không thêm gì vào kho, khoá được che', (t) async {
      await open(t, const KeyToolsPage());
      final a = acc('Lab').copyWith(digits: 8);
      await t.enterText(find.byType(TextField).first, toOtpAuth(a));
      await settle(t);
      expect(find.text('Lab'), findsWidgets);
      expect(find.text('••••••••'), findsOneWidget);
      expect(find.text(l.ctReadSpecial), findsOneWidget);
      expect(vault.accounts, isEmpty);
    });

    testWidgets('dán chữ bất kỳ thì hiện nguyên chữ, không lỗi', (t) async {
      await open(t, const KeyToolsPage());
      for (final bad in ['https://example.com/a', 'otpauth-migration://offline?data=CAE%3D', 'otpauth://totp/x?secret=1']) {
        await t.enterText(find.byType(TextField).first, bad);
        await settle(t);
        expect(find.byType(SelectableText), findsOneWidget, reason: bad);
      }
    });
  });

  group('kiểm tra độ an toàn', () {
    testWidgets('không để lộ tài khoản ẩn, bỏ qua từng mục rồi hiện lại được', (t) async {
      await t.runAsync(() => vault.add([
        acc('GitHub', keyLength: 5).copyWith(recovery: const [RecoveryCode('a'), RecoveryCode('b'), RecoveryCode('c')]),
        acc('Bí mật', seed: 7, keyLength: 5).copyWith(hidden: true),
      ]));
      await open(t, const HealthPage());
      expect(find.textContaining('Bí mật', skipOffstage: false), findsNothing);
      await tap(t, find.text('${l.hWeak} (1)'));
      await tap(t, find.byTooltip(l.ctIgnore).first);
      expect(find.text('${l.hWeak} (1)'), findsNothing);
      expect(vault.ignoredIssues, {'weak:${vault.accounts.first.id}'});
      await tap(t, find.text(l.ctShowAgain));
      expect(find.text('${l.hWeak} (1)'), findsOneWidget);
    });

    testWidgets('một chạm là bật dọn bộ nhớ tạm', (t) async {
      settings.clearClipboard = 0;
      await open(t, const HealthPage());
      await tap(t, find.text(l.ctTapToTurnOn(l.ctClipBad)));
      expect(settings.clearClipboard, 30);
    });
  });

  group('mã dự phòng', () {
    testWidgets('dán cả đoạn, thấy số mã trước khi lưu, không lưu trùng', (t) async {
      await t.runAsync(() => vault.add([acc('GitHub').copyWith(recovery: const [RecoveryCode('abcde-12345')])]));
      await open(t, RecoveryPage(id: vault.accounts.single.id));
      await tap(t, find.byType(FloatingActionButton).evaluate().isEmpty ? find.text(l.recoveryAdd).first : find.byType(FloatingActionButton));
      await t.enterText(find.byType(TextField), '1. abcde-12345\n2. fghij-67890\n');
      await settle(t);
      expect(find.text(l.ctRecoveryFound(2)), findsOneWidget);
      await tap(t, find.text(l.save));
      expect([for (final r in vault.accounts.single.recovery) r.code], ['abcde-12345', 'fghij-67890']);
      await tap(t, find.byTooltip(l.ctPrint));
      expect(device.saved.keys.single, 'recovery-github.html');
      expect(String.fromCharCodes(device.saved.values.single), contains('fghij-67890'));
      expect(vault.activity.first.$2, Event.exportedPlain);
      // Kho chờ thêm một giây rồi mới tính lại giờ tự khoá.
      await t.pump(const Duration(seconds: 2));
    });

    test('trang in không có khoá, bỏ mã đã dùng, chữ lạ không thành thẻ HTML', () {
      final a = acc('<b>x</b>').copyWith(recovery: const [RecoveryCode('used-1', used: true), RecoveryCode('<i>')]);
      final html = buildRecoverySheet(a, title: 'T', help: 'H');
      expect(html, isNot(contains(base32Encode(a.secret))));
      expect(html, isNot(contains('used-1')));
      expect(html, isNot(contains('<i>')));
      expect(html, contains(r'content:"\2610\a0\a0"'));
    });
  });

  group('thùng rác', () {
    testWidgets('chọn vài mục rồi khôi phục cùng lúc', (t) async {
      await t.runAsync(() => vault.add([acc('GitHub'), acc('GitLab', seed: 2), acc('Google', seed: 3)]));
      await t.runAsync(() => vault.moveToTrash(vault.accounts));
      await open(t, const TrashPage());
      await t.longPress(find.text('GitHub'));
      await settle(t);
      await tap(t, find.text('Google'));
      expect(find.text(l.selectedCount(2)), findsOneWidget);
      await tap(t, find.byTooltip(l.restore));
      expect({for (final a in vault.accounts) a.issuer}, {'GitHub', 'Google'});
      expect(vault.trash.single.issuer, 'GitLab');
    });
  });

  group('thống kê', () {
    test('đếm theo ngày, bỏ ngày quá cũ, chịu được dữ liệu hỏng', () async {
      final now = DateTime(2026, 3, 1);
      var m = countUsage({'20250101': 5, '20260228': 2, 'x': 'y'}, now);
      m = countUsage(m, now);
      expect(m, {'20260228': 2, '20260301': 2});
      expect(countUsage('hỏng', now), {'20260301': 1});
      await vault.add([acc('GitHub')]);
      await vault.markUsed(vault.accounts.single);
      final days = vault.usageDays(30);
      expect([days.length, days.last.$2, days.first.$2], [30, 1, 0]);
    });

    testWidgets('không tính và không hiện tài khoản ẩn', (t) async {
      await t.runAsync(() => vault.add([acc('GitHub'), acc('Bí mật', seed: 2).copyWith(hidden: true)]));
      for (final a in vault.accounts) {
        await t.runAsync(() => vault.markUsed(a));
      }
      await open(t, const StatsPage());
      expect(find.textContaining('GitHub'), findsWidgets);
      expect(find.textContaining('Bí mật', skipOffstage: false), findsNothing);
    });
  });

  testWidgets('mọi trang vừa màn 320 px với chữ to gấp đôi, ở vài ngôn ngữ dài', (t) async {
    await t.runAsync(() => vault.add([
      for (final (i, n) in ['GitHub', 'Vietcombank', 'Một tên dịch vụ rất dài để thử xuống dòng'].indexed)
        acc(n, seed: i + 1, name: 'mot.dia.chi.rat.dai@congty-cua-toi.example.com', keyLength: i == 0 ? 5 : 20)
            .copyWith(recovery: i == 0 ? const [RecoveryCode('abcde-12345'), RecoveryCode('x', used: true)] : null),
    ]));
    await t.runAsync(() => vault.add([acc('Cũ', seed: 9)]));
    await t.runAsync(() => vault.moveToTrash([vault.accounts.last]));
    for (final a in vault.accounts) {
      await t.runAsync(() => vault.markUsed(a));
    }
    t.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final id = vault.accounts.first.id;
    final pages = <Widget Function()>[
      () => const HealthPage(),
      () => RecoveryPage(id: id),
      () => const TrashPage(),
      () => const StatsPage(),
      () => const KeyToolsPage(),
      () => const PasswordPage(),
      () => const PasswordCheckPage(),
      () => const DirectoryPage(),
      () => EditPage(account: vault.accounts.first),
      () => const EditPage(),
      () => const Scaffold(body: IconPicker('GitHub')),
    ];
    for (final locale in const [Locale('vi'), Locale('de'), Locale('ru')]) {
      for (final page in pages) {
        await t.pumpWidget(app(page(), locale: locale, text: 2, brightness: Brightness.dark));
        await t.pump(const Duration(milliseconds: 300));
        for (final s in find.byType(Scrollable).evaluate().toList()) {
          final p = (s as StatefulElement).state as ScrollableState;
          if (p.mounted && p.position.axis == Axis.vertical && p.position.hasContentDimensions) p.position.jumpTo(p.position.maxScrollExtent);
        }
        await t.pump(const Duration(milliseconds: 300));
        expect(t.takeException(), isNull, reason: '$locale ${page().runtimeType}');
        await t.pumpWidget(const SizedBox());
      }
    }
  });
}
