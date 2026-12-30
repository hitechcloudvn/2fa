import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/l10n/app_localizations.dart';
import 'package:hitechcloud_2fa/src/data/activity.dart';
import 'package:hitechcloud_2fa/src/data/backup.dart';
import 'package:hitechcloud_2fa/src/data/elapsed.dart';
import 'package:hitechcloud_2fa/src/data/print_sheet.dart';
import 'package:hitechcloud_2fa/src/data/settings.dart';
import 'package:hitechcloud_2fa/src/data/sync.dart';
import 'package:hitechcloud_2fa/src/data/vault.dart';
import 'package:hitechcloud_2fa/src/ui/account_card.dart';
import 'package:hitechcloud_2fa/src/ui/core_messages.dart';
import 'package:hitechcloud_2fa/src/ui/languages.dart';
import 'package:hitechcloud_2fa/src/ui/tags_page.dart';

import 'fake_device.dart';

Account acc(String issuer, [int seed = 1, List<RecoveryCode> recovery = const []]) =>
    Account(issuer: issuer, name: 'an', secret: Uint8List.fromList([seed, 2, 3, 4, 5, 6, 7, 8, 9, 10]), recovery: recovery);

void main() {
  late Directory dir;
  late FakeDevice device;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('htc2fa');
    device = FakeDevice(dir);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<Vault> reopen() async {
    final v = Vault(device, dir);
    await v.init();
    return v;
  }

  Future<Vault> filled() async {
    final v = await reopen();
    await v.create();
    await v.add([acc('GitHub'), acc('Google', 2)]);
    return v;
  }

  test('khoá bằng máy: khởi động không đọc khoá ra trước khi xác thực', () async {
    await (await filled()).setLock(password: null, deviceAuth: true);
    device.reads = 0;
    final v = await reopen();
    device.authResult = false;
    await v.unlockWithDevice('');
    expect([v.status, device.reads], [VaultStatus.locked, 0]);
  });

  test('gỡ khoá khỏi máy không thành thì vẫn khoá, lần mở sau gỡ tiếp', () async {
    final v = await filled();
    device.deleteWorks = false;
    await v.setLock(password: 'mậtkhẩu1', deviceAuth: false);
    expect(device.key, isNotNull);
    expect((await reopen()).status, VaultStatus.locked);
    device.deleteWorks = true;
    expect((await reopen()).status, VaultStatus.locked);
    expect(device.key, isNull);
  });

  test('mất khoá trong máy: còn mật khẩu thì vẫn mở được, không thì báo cần khôi phục', () async {
    final v = await filled();
    await v.setLock(password: 'mậtkhẩu1', deviceAuth: true);
    device.key = null;
    final w = await reopen();
    await expectLater(w.unlockWithDevice(''), throwsFormatException);
    await w.unlockWithPassword('mậtkhẩu1');
    expect(w.accounts, hasLength(2));
    await w.setLock(password: null, deviceAuth: true);
    device.key = null;
    final x = await reopen();
    expect(await x.unlockWithDevice(''), isFalse);
    expect(x.status, VaultStatus.lost);
  });

  test('tệp kho hỏng hoặc kho khoá lỗi: báo lỗi, giữ nguyên tệp, thử lại được', () async {
    await filled();
    final file = File('${dir.path}/vault.json'), good = file.readAsBytesSync();
    file.writeAsStringSync('hỏng');
    final v = await reopen();
    expect([v.status, v.error, file.readAsStringSync()], [VaultStatus.failed, isNotNull, 'hỏng']);
    file.writeAsBytesSync(good);
    await v.init();
    expect([v.status, v.accounts.length], [VaultStatus.unlocked, 2]);
    device.keystoreWorks = false;
    expect((await reopen()).status, VaultStatus.failed);
  });

  test('kho khoá giữa lúc đang sao lưu: bản sao lưu không bị thay bằng bản trống', () async {
    final v = await filled();
    final backup = BackupService(v, await Settings.load(dir));
    addTearDown(backup.dispose);
    await v.setLock(password: 'mậtkhẩu1', deviceAuth: false);
    await v.setLocal(BackupService.passwordKey, 'mật khẩu sao lưu');
    final running = backup.run();
    await v.lock();
    final (accounts, _) = await BackupEnvelope.decrypt((await running).readAsBytesSync(), 'mật khẩu sao lưu');
    expect(accounts, hasLength(2));
    await expectLater(backup.encrypt('x'), throwsStateError);
  });

  test('đang đồng bộ mà kho khoá thì không ghi gì vào kho', () async {
    final cloud = Directory('${dir.path}/cloud')..createSync();
    final v = await filled();
    await v.setLock(password: 'mậtkhẩu1', deviceAuth: false);
    final sync = SyncService(v);
    addTearDown(sync.dispose);
    final connecting = sync.connect({'provider': 'folder', 'path': cloud.path}, 'mật khẩu sao lưu');
    final failed = expectLater(connecting, throwsA(isA<RemoteException>()));
    await v.lock();
    await failed;
    final w = await reopen();
    await w.unlockWithPassword('mậtkhẩu1');
    expect([w.accounts.length, SyncService(w).enabled], [2, false]);
  });

  test('sai mật khẩu nhiều lần phải chờ, tắt mở ứng dụng không xoá được', () async {
    var s = await Settings.load(dir);
    for (var i = 0; i < 4; i++) {
      s.passwordFailed();
    }
    expect(s.retryIn, Duration.zero);
    s.passwordFailed();
    expect(s.retryIn.inSeconds, inInclusiveRange(28, 30));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    s = await Settings.load(dir);
    expect([s.failures, s.retryIn > Duration.zero], [5, true]);
    s.passwordAccepted();
    expect([s.failures, s.retryIn], [0, Duration.zero]);
    // Chờ ghi xong rồi thư mục tạm mới được xoá.
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });

  test('chỉnh lùi đồng hồ không kéo dài được thời gian chưa khoá', () {
    var now = DateTime(2026, 1, 1, 12);
    final e = Elapsed(() => now);
    now = now.add(const Duration(minutes: 3));
    expect(e.value, const Duration(minutes: 3));
    now = now.subtract(const Duration(hours: 1));
    expect(e.value > const Duration(days: 1), isTrue);
  });

  test('hộp thoại hệ thống chỉ hoãn tự khoá trong giới hạn', () async {
    final v = await filled();
    expect(v.pauseLimit, Duration.zero);
    await v.withoutAutoLock(() async => expect(v.pauseLimit, const Duration(minutes: 2)));
    await v.withoutAutoLock(() async => expect(v.pauseLimit, const Duration(minutes: 5)), limit: const Duration(minutes: 5));
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    expect(v.pauseLimit, Duration.zero);
  });

  test('nhật ký nằm trong kho, có trần, không ghi khi đang khoá', () async {
    final v = await filled();
    for (var i = 0; i < 205; i++) {
      await v.record(Event.exported, i);
    }
    expect([v.activity.length, v.activity.first.$3], [200, '204']);
    expect(File('${dir.path}/vault.json').readAsStringSync(), isNot(contains('exported')));
    await v.setLock(password: 'mậtkhẩu1', deviceAuth: false);
    await v.lock();
    await v.record(Event.exported, 1);
    expect(v.activity, isEmpty);
  });

  test('bản in: có mã QR, bỏ mã dự phòng đã dùng, không cho chèn HTML', () {
    final html = buildPrintSheet([
      acc('<script>alert(1)</script>', 1, const [RecoveryCode('còn-dùng'), RecoveryCode('đã-dùng', used: true)]),
    ], title: 'T', warning: 'W', recovery: 'R');
    expect(html, isNot(contains('<script')));
    expect([html.contains('<svg'), html.contains('còn-dùng'), html.contains('đã-dùng')], [true, true, false]);
  });

  test('chia nhóm mã và tách nhãn', () {
    expect([for (final n in [3, 2, 0]) groupCode('123456', n)], ['123 456', '12 34 56', '123456']);
    expect([groupCode('12345678', 3), groupCode('1234567', 3), groupCode('AB12C', 3)], ['1234 5678', '123 456 7', 'AB12C']);
    expect(parseTags('Công việc, , 個人、Công việc，x'), ['Công việc', '個人', 'x']);
  });

  test('chọn ngôn ngữ theo máy', () {
    expect(localeKey(resolveLocale(const [Locale('zh', 'TW')])), 'zh_Hant');
    expect(localeKey(resolveLocale(const [Locale('zh', 'CN')])), 'zh');
    expect(localeKey(resolveLocale(const [Locale('sv'), Locale('fr', 'CA')])), 'fr');
    expect(localeKey(resolveLocale(const [Locale('sv')])), 'en');
    expect(languageNames.keys.toSet(), {for (final l in AppLocalizations.supportedLocales) localeKey(l)});
    // Lõi viết sẵn bằng tiếng Việt, mọi ngôn ngữ khác cần bảng dịch.
    expect(coreMessages.keys.toSet(), languageNames.keys.toSet().difference({'vi'}));
  });
}
