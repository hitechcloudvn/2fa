import 'dart:async';
import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/l10n/app_localizations.dart';
import 'package:hitechcloud_2fa/src/data/backup.dart';
import 'package:hitechcloud_2fa/src/data/browser.dart';
import 'package:hitechcloud_2fa/src/data/settings.dart';
import 'package:hitechcloud_2fa/src/data/sync.dart';
import 'package:hitechcloud_2fa/src/data/vault.dart';
import 'package:hitechcloud_2fa/src/ui/account_card.dart';
import 'package:hitechcloud_2fa/src/ui/account_detail.dart';
import 'package:hitechcloud_2fa/src/ui/code_page.dart';
import 'package:hitechcloud_2fa/src/ui/common.dart';
import 'package:hitechcloud_2fa/src/ui/edit_page.dart';
import 'package:hitechcloud_2fa/src/ui/home_page.dart';
import 'package:hitechcloud_2fa/src/ui/reorder_page.dart';
import 'package:hitechcloud_2fa/src/ui/settings_page.dart';
import 'package:hitechcloud_2fa/src/ui/tag_style.dart';
import 'package:hitechcloud_2fa/src/ui/tags_page.dart';
import 'package:hitechcloud_2fa/src/ui/theme.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'fake_device.dart';

void main() {
  late Directory dir;
  late Vault vault;
  late Settings settings;
  String? copied;

  Account acc(String issuer, int seed, {List<String> tags = const [], int lastUsed = 0, int period = 30, bool hidden = false, String note = ''}) => Account(
      issuer: issuer, name: 'an$seed', secret: Uint8List.fromList(List.filled(20, seed)), tags: tags, lastUsed: lastUsed, period: period, hidden: hidden, note: note);

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    copied = null;
    PackageInfo.setMockInitialValues(appName: '', packageName: '', version: '1.0.0', buildNumber: '1', buildSignature: '');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      if (call.method == 'Clipboard.getData') return {'text': copied};
      return null;
    });
  });

  /// Mã hoá và ghi tệp chạy thật, nên phải nhường cho chúng chạy giữa hai lần vẽ.
  Future<void> settle(WidgetTester t, [int ms = 300]) async {
    var saved = false;
    unawaited(vault.saved.then((_) => saved = true));
    // Đĩa chậm thì chờ thêm, nhưng vẫn phải vẽ: kho ghi trong cùng luồng với đồng hồ giả.
    for (var i = 0, after = 0; after < 6 && i < 400; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await t.pump(Duration(milliseconds: ms ~/ 6));
      if (saved) after++;
    }
  }

  Future<void> start(WidgetTester t, List<Account> accounts, {Size size = const Size(400, 840), Widget home = const HomePage()}) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      dir = Directory.systemTemp.createTempSync('htc2fa');
      vault = Vault(FakeDevice(dir), dir);
      settings = await Settings.load(dir);
      settings
        ..hideBackupHint = true
        ..clearClipboard = 0;
      await vault.init();
      await vault.create();
      if (accounts.isNotEmpty) await vault.add(accounts);
    });
    final sync = SyncService(vault);
    addTearDown(() {
      sync.dispose();
      dir.deleteSync(recursive: true);
    });
    await t.pumpWidget(Services(
      vault: vault,
      settings: settings,
      sync: sync,
      backup: BackupService(vault, settings),
      browser: BrowserService(vault, settings),
      device: vault.device,
      child: ListenableBuilder(
        listenable: settings,
        builder: (_, _) => MaterialApp(
            theme: themeOf(settings, Brightness.light),
            locale: const Locale('vi'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: home),
      ),
    ));
    await settle(t, 1500);
    // Lần vẽ cuối không được để lại hẹn giờ nào.
    addTearDown(() => t.pumpWidget(const SizedBox()));
  }

  Future<void> chord(WidgetTester t, LogicalKeyboardKey k) async {
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(k);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(t);
  }

  /// Mã đúng lúc này hoặc một chu kỳ quanh đó, vì phép thử có thể chạy qua ranh giới chu kỳ.
  Matcher codeOf(String issuer, {List<int> steps = const [0, 1]}) {
    final a = vault.accounts.firstWhere((a) => a.issuer == issuer), now = DateTime.now();
    return isIn([for (final s in steps) generateCode(a, now.add(Duration(seconds: a.period * s)))]);
  }

  test('mọi màu nhấn, kể cả màu tự chọn, đạt 4,5:1; tương phản cao đạt 7:1', () {
    void check(Accent a, Color custom, {required bool high, required double least}) {
      for (final b in Brightness.values) {
        for (final black in [false, true]) {
          final c = buildTheme(b, accent: a, custom: custom, pureBlack: black, highContrast: high).colorScheme;
          for (final back in [c.surface, c.surfaceContainerLow]) {
            expect(contrast(c.primary, back), greaterThanOrEqualTo(least), reason: '$a $custom $b trên $back');
            expect(contrast(c.onSurfaceVariant, back), greaterThanOrEqualTo(least));
          }
          expect(contrast(c.onPrimary, c.primary), greaterThanOrEqualTo(4.5), reason: '$a $custom $b chữ trên nút');
        }
      }
    }

    for (final high in [false, true]) {
      for (final a in Accent.values) {
        check(a, const Color(0xFFFFEE00), high: high, least: high ? 7 : 4.5);
      }
      for (var h = 0; h < 360; h += 15) {
        for (final s in [0.0, .5, 1.0]) {
          check(Accent.custom, HSLColor.fromAHSL(1, h.toDouble(), s, .5).toColor(), high: high, least: high ? 7 : 4.5);
        }
      }
    }
  });

  testWidgets('tuỳ chọn thẻ gọn của bản cũ vẫn giữ', (t) async {
    await start(t, []);
    await t.runAsync(() async {
      final old = Directory('${dir.path}/cu')..createSync();
      File('${old.path}/settings.json').writeAsStringSync('{"compact":true}');
      final s = await Settings.load(old);
      expect(s.layout, CardLayout.compact);
      s.layout = CardLayout.grid;
      expect(s.compact, isFalse);
    });
  });

  testWidgets('nhịp 100 ms không dựng lại thẻ nào khi mã chưa đổi', (t) async {
    await start(t, [for (var i = 1; i < 7; i++) acc('Dịch vụ $i', i, period: 3000)]);
    var built = 0;
    debugOnRebuildDirtyWidget = (_, _) => built++;
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    debugOnRebuildDirtyWidget = null;
    debugPrint('Số widget dựng lại trong một giây: $built');
    expect(built, lessThan(5));
  });

  testWidgets('ba kiểu danh sách không tràn ở 320 điểm với chữ gấp đôi', (t) async {
    await start(t, [acc('HiTechCloud', 1, tags: ['Công việc']), acc('Một dịch vụ có tên rất dài để thử', 2), acc('GitHub', 3)], size: const Size(320, 640));
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    // Vài giây cuối thẻ có thêm mã kế tiếp, là lúc chật nhất.
    for (final (left, layout) in [for (final x in [20000, 8000]) for (final y in CardLayout.values) (x, y)]) {
      for (final timer in TimerStyle.values) {
        for (final zoom in [1.0, 2.0]) {
          t.platformDispatcher.textScaleFactorTestValue = zoom;
          settings
            ..clockOffset = remaining(vault.accounts.first, DateTime.now()).inMilliseconds - left
            ..layout = layout
            ..timerStyle = timer
            ..brandColor = true;
          await settle(t);
          expect(t.takeException(), isNull, reason: '$layout $timer $zoom $left');
        }
      }
    }
    t.platformDispatcher.textScaleFactorTestValue = 1;
    settings.layout = CardLayout.grid;
    await settle(t);
    // Điện thoại nhỏ nhất vẫn có hai cột.
    expect(t.getTopLeft(find.byType(AccountCard).at(0)).dy, t.getTopLeft(find.byType(AccountCard).at(1)).dy);
  });

  testWidgets('chạm: chép, mở phóng to, hoặc phải chạm hai lần', (t) async {
    await start(t, [acc('GitHub', 1)]);
    await t.tap(find.text('GitHub'));
    await settle(t);
    expect(copied, codeOf('GitHub'));
    copied = null;
    settings.tap = TapAction.doubleTap;
    await settle(t);
    await t.tap(find.text('GitHub'));
    await settle(t, 1000);
    expect(copied, isNull);
    await t.tap(find.text('GitHub'));
    await t.pump(const Duration(milliseconds: 80));
    await t.tap(find.text('GitHub'));
    await settle(t);
    expect(copied, codeOf('GitHub'));
    copied = null;
    settings.tap = TapAction.view;
    await settle(t);
    await t.tap(find.text('GitHub'));
    await settle(t, 1000);
    expect([copied, find.byType(CodePage).evaluate().length], [null, 1]);
  });

  testWidgets('chép mã kế tiếp theo ngưỡng đã đặt', (t) async {
    await start(t, [acc('GitHub', 1)]);
    final a = vault.accounts.single;
    // Chỉnh giờ để mã chỉ còn khoảng 6 giây.
    final left = remaining(a, DateTime.now()).inMilliseconds;
    settings.clockOffset = left - 6000;
    final now = clockOf(settings)(), current = generateCode(a, now), next = generateCode(a, now.add(const Duration(seconds: 30)));
    await t.runAsync(() async {
      expect(await takeCode(settings, vault, a), 0);
      expect(copied, current);
      settings.nextEarly = 10;
      expect(await takeCode(settings, vault, a), inInclusiveRange(4, 6));
      expect(copied, next);
      settings.nextEarly = 0;
      expect(await takeCode(settings, vault, a), 0);
      expect(await takeCode(settings, vault, a, next: true), greaterThan(0));
      expect(copied, next);
    });
  });

  testWidgets('vuốt thẻ làm đúng việc đã chọn, vuốt ngắn thì không, chuột không vuốt được', (t) async {
    await start(t, [acc('GitHub', 1)]);
    settings.swipeLeft = SwipeAction.pin;
    await settle(t);
    await t.drag(find.byType(AccountCard), const Offset(60, 0));
    await settle(t);
    expect(copied, isNull);
    await t.drag(find.byType(AccountCard), const Offset(140, 0));
    await settle(t);
    expect(copied, codeOf('GitHub', steps: const [1, 2]));
    await t.drag(find.byType(AccountCard), const Offset(-140, 0));
    await settle(t);
    expect(vault.accounts.single.pinned, isTrue);
    await t.drag(find.byType(AccountCard), const Offset(-140, 0), kind: PointerDeviceKind.mouse);
    await settle(t);
    expect(vault.accounts.single.pinned, isTrue);
    settings.swipeLeft = SwipeAction.edit;
    await settle(t);
    await t.drag(find.byType(AccountCard), const Offset(-140, 0));
    await settle(t, 1000);
    expect(find.byType(EditPage), findsOneWidget);
  });

  testWidgets('một chạm che hết mã và tên; chạm vào thẻ thì chỉ thẻ đó hiện', (t) async {
    await start(t, [acc('GitHub', 1, tags: ['Bí mật']), acc('Google', 2)]);
    final code = generateCode(vault.accounts.first, DateTime.now());
    await t.tap(find.byTooltip('Che mọi mã và tên'));
    await settle(t);
    for (final x in ['GitHub', 'Google', 'an1', 'Bí mật', ...code.split('')]) {
      expect(find.text(x), findsNothing, reason: x);
    }
    final handle = t.ensureSemantics();
    expect(find.bySemanticsLabel(RegExp('GitHub|an1')), findsNothing);
    handle.dispose();
    await t.tap(find.byType(AccountCard).first);
    await settle(t);
    expect([find.text('GitHub').evaluate().length, find.text('Google').evaluate().length, copied], [1, 0, null]);
    await t.tap(find.byTooltip('Thôi che'));
    await settle(t);
    expect(find.text('Google'), findsOneWidget);
  });

  testWidgets('lọc theo nhiều nhãn, vừa dùng, gập nhóm và nhớ nhóm đã gập', (t) async {
    await start(t, [
      acc('GitHub', 1, tags: ['Việc', 'Máy chủ']), acc('Google', 2, tags: ['Riêng'], lastUsed: 5), acc('Zalo', 3, tags: ['Việc'], lastUsed: 9), //
      acc('Steam', 4), acc('Zoom', 5), acc('Figma', 6),
    ], size: const Size(800, 1400));
    Finder chip(String s) => find.widgetWithText(ChoiceChip, s);
    List<String> shown() => [for (final c in t.widgetList<AccountCard>(find.byType(AccountCard))) c.account.issuer];
    await t.tap(chip('Việc'));
    await t.pump();
    await t.tap(chip('Máy chủ'));
    await settle(t);
    expect(shown(), unorderedEquals(['GitHub', 'Zalo']));
    await t.tap(find.text('Có một trong các nhãn'));
    await settle(t);
    expect(shown(), ['GitHub']);
    await t.tap(find.text('Có đủ các nhãn'));
    await t.pump();
    await t.tap(chip('Tất cả'));
    await t.pump();
    await t.tap(chip('Vừa dùng'));
    await settle(t);
    expect(shown(), ['Zalo', 'Google']);
    await t.tap(chip('Tất cả'));
    settings.listGroup = ListGroup.tag;
    await settle(t);
    // GitHub có hai nhãn nên hiện hai lần, không được đụng nhau.
    expect(shown().where((x) => x == 'GitHub'), hasLength(2));
    await t.tap(find.text('Chưa có nhãn'));
    await settle(t);
    expect(shown(), isNot(contains('Steam')));
    expect(vault.localValue('foldedGroups'), ['rest']);
    // Đang tìm thì nhóm gập cũng mở, để không giấu mất kết quả.
    await t.enterText(find.byType(TextField), 'steam');
    await settle(t);
    expect(shown(), ['Steam']);
    await t.tap(find.byTooltip('Xoá nội dung'));
    await settle(t);
  });

  testWidgets('phím mũi tên đi trong danh sách, Enter chép mã, bấm lên ở hàng đầu thì về ô tìm', (t) async {
    await start(t, [for (final (i, n) in ['GitHub', 'Google', 'Zalo'].indexed) acc(n, i + 1)]);
    await t.tap(find.byType(TextField));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(t);
    expect(copied, codeOf('Google'));
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    expect(t.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
    // Esc xong gõ tiếp vẫn là tìm.
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.keyZ, character: 'z');
    await settle(t);
    expect(find.byType(AccountCard), findsOneWidget);
    await t.tap(find.byTooltip('Xoá nội dung'));
    await settle(t);
  });

  testWidgets('đã cuộn xuống thì mũi tên bắt đầu từ thẻ đang thấy, không phải thẻ đã khuất', (t) async {
    await start(t, [for (var i = 1; i < 15; i++) acc('Dịch vụ $i', i)]);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -330));
    await settle(t, 1000);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    final node = FocusManager.instance.primaryFocus!;
    expect(node.debugLabel, 'thẻ');
    expect(node.rect.top, inInclusiveRange(60, 400));
    // Đi tiếp thì danh sách cuộn theo, thẻ đang chọn luôn nằm trong màn hình.
    for (var i = 0; i < 7; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(t);
    }
    expect(FocusManager.instance.primaryFocus!.rect.bottom, lessThanOrEqualTo(840));
  });

  testWidgets('đóng trình đơn hoặc trang con xong thì phím tắt và mũi tên vẫn chạy', (t) async {
    await start(t, [acc('GitHub', 1), acc('Google', 2)]);
    await t.tap(find.byTooltip('Trình đơn'));
    await settle(t, 1000);
    await t.tap(find.text('Quản lý nhãn'));
    await settle(t, 1000);
    await t.tap(find.byType(BackButton));
    await settle(t, 1000);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(t);
    expect(copied, codeOf('GitHub'));
    await chord(t, LogicalKeyboardKey.keyK);
    expect(find.byType(Dialog), findsOneWidget);
  });

  testWidgets('rê chuột hiện nút nhanh, không làm thẻ xê dịch', (t) async {
    await start(t, [acc('GitHub', 1)], size: const Size(1000, 700));
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    expect(find.byTooltip('Ghim lên đầu'), findsNothing);
    final size = t.getSize(find.byType(AccountCard));
    await mouse.moveTo(t.getCenter(find.byType(AccountCard)));
    await settle(t);
    expect(t.getSize(find.byType(AccountCard)), size);
    await t.tap(find.byTooltip('Ghim lên đầu'));
    await settle(t);
    expect([vault.accounts.single.pinned, copied], [true, null]);
  });

  testWidgets('ô tìm nhanh: chép mã, mở trang, tìm trong cài đặt; đang che thì không lộ tên', (t) async {
    await start(t, [acc('GitHub', 1), acc('Google', 2), acc('Bí ẩn', 3, hidden: true)]);
    Finder inBox(String s) => find.descendant(of: find.byType(Dialog), matching: find.text(s));
    await chord(t, LogicalKeyboardKey.keyK);
    expect([inBox('GitHub').evaluate().length, inBox('Bí ẩn').evaluate().length], [1, 0]);
    await t.enterText(find.byType(TextField).last, 'goog');
    await t.testTextInput.receiveAction(TextInputAction.go);
    await settle(t, 1000);
    expect(copied, codeOf('Google'));

    await chord(t, LogicalKeyboardKey.keyK);
    await t.enterText(find.byType(TextField).last, 'quan ly nhan');
    await t.pump();
    await t.testTextInput.receiveAction(TextInputAction.go);
    await settle(t, 1000);
    expect(find.byType(TagsPage), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await settle(t, 1000);

    await chord(t, LogicalKeyboardKey.keyK);
    await t.enterText(find.byType(TextField).last, 'tuong phan');
    await t.pump();
    await t.testTextInput.receiveAction(TextInputAction.go);
    await settle(t, 1000);
    expect([find.byType(SettingsPage).evaluate().length, find.text('Tương phản cao').evaluate().length, find.text('Ngôn ngữ').evaluate().length], [1, 1, 0]);
    await t.tap(find.byType(BackButton));
    await settle(t, 1000);

    settings.privacy = true;
    await chord(t, LogicalKeyboardKey.keyK);
    expect(inBox('GitHub'), findsNothing);
  });

  testWidgets('cửa sổ rộng có khung chi tiết theo thẻ vừa chạm, che theo tuỳ chọn', (t) async {
    await start(t, [acc('GitHub', 1), acc('Google', 2, tags: ['Riêng'], note: 'số cũ 0901')], size: const Size(1280, 800));
    Finder inPane(String s) => find.descendant(of: find.byType(AccountDetail), matching: find.text(s));
    expect(inPane('GitHub'), findsOneWidget);
    await t.tap(find.text('Google').first);
    await settle(t);
    expect([inPane('Google').evaluate().length, inPane('Riêng').evaluate().length, inPane('Số lần chép mã: 1').evaluate().length], [1, 1, 1]);
    expect(find.text('số cũ 0901'), findsOneWidget);
    settings.privacy = true;
    await settle(t);
    expect([inPane('Google').evaluate().length, find.text('số cũ 0901').evaluate().length], [0, 0]);
    settings
      ..privacy = false
      ..detailPane = false;
    await settle(t);
    expect(find.byType(AccountDetail), findsNothing);
  });

  testWidgets('màu nhãn đi theo khi đổi tên, mất khi bỏ nhãn; trang sắp thứ tự không lộ tài khoản ẩn', (t) async {
    await start(t, [acc('GitHub', 1, tags: ['Việc'])], home: const TagsPage());
    await t.tap(find.byTooltip('Màu và biểu tượng của nhãn'));
    await settle(t, 1000);
    final handle = t.ensureSemantics();
    // Bấm liền hai lần, chưa kịp ghi đĩa ở giữa.
    await t.tap(find.bySemanticsLabel('Màu 3'));
    await t.tap(find.bySemanticsLabel('Biểu tượng 2'));
    await settle(t);
    handle.dispose();
    expect(tagStyles(vault)['Việc'], (color: 2, icon: 1));
    unawaited(moveTagStyle(vault, 'Việc', 'Cơ quan'));
    await settle(t, 1000);
    await settle(t, 1000);
    expect(tagStyles(vault), {'Cơ quan': (color: 2, icon: 1)});
    unawaited(moveTagStyle(vault, 'Cơ quan', null));
    await settle(t, 1000);
    await settle(t, 1000);
    expect(tagStyles(vault), isEmpty);
    unawaited(vault.add([acc('Bí ẩn', 9, hidden: true)]));
    t.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(builder: (_) => const ReorderPage()));
    await settle(t, 1000);
    expect([find.text('GitHub').evaluate().length, find.text('Bí ẩn').evaluate().length], [1, 0]);
  });

  testWidgets('cài đặt: tìm, xem riêng một nhóm, thẻ mẫu đổi theo, tự chọn màu', (t) async {
    await start(t, [], home: const SettingsPage());
    await t.enterText(find.byType(TextField), 'khong co gi nhu vay');
    await t.pump();
    expect(find.text('Không có cài đặt nào khớp'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'vuot');
    await t.pump();
    expect([find.text('Vuốt thẻ sang phải').evaluate().length, find.text('Mật khẩu ứng dụng').evaluate().length], [1, 0]);
    await t.tap(find.byTooltip('Xoá nội dung'));
    await t.pump();
    await t.ensureVisible(find.widgetWithText(ChoiceChip, 'Danh sách và thẻ'));
    await t.pump();
    await t.tap(find.widgetWithText(ChoiceChip, 'Danh sách và thẻ'));
    await settle(t);
    expect([find.byType(AccountCard).evaluate().length, find.text('Mật khẩu ứng dụng').evaluate().length], [1, 0]);
    final before = t.getSize(find.byType(AccountCard)).height;
    settings.layout = CardLayout.compact;
    await settle(t);
    expect(t.getSize(find.byType(AccountCard)).height, lessThan(before));
    await t.ensureVisible(find.widgetWithText(ChoiceChip, 'Hiển thị'));
    await t.pump();
    await t.tap(find.widgetWithText(ChoiceChip, 'Hiển thị'));
    await settle(t);
    await t.tap(find.byTooltip('Tự chọn màu'));
    await settle(t, 1000);
    await t.tap(find.byType(Slider).first);
    await t.pump();
    await t.tap(find.text('Xong'));
    await settle(t, 1000);
    expect(settings.accent, Accent.custom);
    expect(settings.customAccent, isNot(0xFF0560E8));
  });
}
