import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:authcore/authcore.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/src/app.dart';
import 'package:hitechcloud_2fa/src/data/backup.dart';
import 'package:hitechcloud_2fa/src/data/elapsed.dart';
import 'package:hitechcloud_2fa/src/data/pairing.dart';
import 'package:hitechcloud_2fa/src/data/settings.dart';
import 'package:hitechcloud_2fa/src/data/sync.dart';
import 'package:hitechcloud_2fa/src/data/vault.dart';
import 'package:hitechcloud_2fa/src/platform/icon_image.dart';
import 'package:hitechcloud_2fa/src/platform/qr_image.dart';
import 'package:hitechcloud_2fa/src/ui/common.dart';
import 'package:hitechcloud_2fa/src/ui/edit_page.dart';
import 'package:hitechcloud_2fa/src/ui/home_page.dart';
import 'package:image/image.dart' as img;

import 'browser_test.dart' show qrPng;
import 'fake_device.dart';

Account acc(String issuer, [int seed = 1, OtpType type = OtpType.totp]) =>
    Account(issuer: issuer, name: 'an', type: type, secret: Uint8List.fromList([seed, 2, 3, 4, 5, 6, 7, 8, 9, 10]));

/// Mỗi bài ở đây là một lỗi từng có thật. Đừng nới lỏng khi sửa mã nguồn.
void main() {
  late Directory dir;
  late FakeDevice device;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('htc2fa');
    device = FakeDevice(dir);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<Vault> filled([List<Account>? items]) async {
    final v = Vault(device, dir);
    await v.init();
    await v.create();
    await v.add(items ?? [acc('GitHub'), acc('Google', 2)]);
    return v;
  }

  Future<void> until(FutureOr<bool> Function() ok) async {
    for (var i = 0; i < 100 && !await ok(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(await ok(), isTrue);
  }

  group('kho', () {
    test('thao tác từ một bản cũ không đè mất thay đổi vừa đồng bộ về', () async {
      final v = await filled([acc('GitHub', 1, OtpType.hotp)]), old = v.accounts.single;
      // Máy khác vừa đổi tên và dùng thêm ba mã, trong lúc bảng chọn ở máy này còn mở.
      final newer = old.copyWith(name: 'tên mới', counter: 3).edited();
      await v.applySync([newer]);
      await v.edit([old], (a) => a.copyWith(pinned: true));
      expect([v.accounts.single.name, v.accounts.single.counter, v.accounts.single.pinned], ['tên mới', 3, true]);
      await v.moveToTrash([old]);
      expect([v.trash.single.name, v.trash.single.counter], ['tên mới', 3]);
      expect(v.trash.single.updatedAt, greaterThan(newer.updatedAt));
    });
    test('huỷ hỏi mật khẩu khi tạo kho mới thì kho cũ còn nguyên chỗ', () async {
      await filled();
      final file = File('${dir.path}/vault.json'), before = file.readAsBytesSync();
      device.keystoreWorks = false;
      final v = Vault(device, dir);
      await v.init();
      expect(v.status, VaultStatus.failed);
      await expectLater(v.create(), throwsException);
      expect(file.existsSync() && file.readAsBytesSync().length == before.length, isTrue);
      device.keystoreWorks = true;
      await v.init();
      expect([v.status, v.accounts.length], [VaultStatus.unlocked, 2]);
      await v.create(password: 'mậtkhẩu1');
      expect(dir.listSync().where((f) => f.path.contains('.lost-')), hasLength(1));
    });
    test('ghép máy xong thì các dịch vụ biết có dữ liệu mới để sao lưu và đồng bộ', () async {
      final v = await filled(), seen = v.revision;
      await receiveAccounts(v, PairingPayload([acc('Zalo', 3)]), 'Máy A');
      expect([v.accounts.length, v.revision > seen], [3, true]);
    });
  });

  test('tuỳ chọn đang ghi mà mất điện thì bản cũ còn nguyên', () async {
    final s = await Settings.load(dir);
    s.wipeAfterFailures = true;
    await until(() async => (await Settings.load(dir)).wipeAfterFailures);
    // Không ghi thẳng lên tệp đang dùng: tệp cũ giữ nguyên số hiệu tới khi bản mới xong hẳn.
    final file = File('${dir.path}/settings.json'), held = await file.open();
    s.compact = true;
    await until(() async => (await Settings.load(dir)).compact);
    expect(String.fromCharCodes(await held.read(1000)), isNot(contains('compact')));
    await held.close();
  });

  group('sao lưu', () {
    test('khoá ngay sau khi thêm: lần mở sau vẫn sao lưu bù', () async {
      final v = await filled(), settings = await Settings.load(dir), backup = BackupService(v, settings);
      addTearDown(backup.dispose);
      await v.setLock(password: 'mậtkhẩu1', deviceAuth: false);
      await v.setLocal(BackupService.passwordKey, 'mật khẩu sao lưu');
      await backup.run();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await v.add([acc('Zalo', 3)]);
      await v.lock();
      await v.unlockWithPassword('mậtkhẩu1');
      await until(() async {
        final (list, _) = await BackupEnvelope.decrypt((await BackupService.list(backup.folder)).first.readAsBytesSync(), 'mật khẩu sao lưu');
        return list.length == 3;
      });
      // Đã sao lưu đủ rồi thì mở khoá không ghi lại nữa.
      final last = settings.lastBackup;
      await v.lock();
      await v.unlockWithPassword('mậtkhẩu1');
      await Future<void>.delayed(const Duration(seconds: 4));
      expect(settings.lastBackup, last);
    });
    test('từng có bản mang ngày tương lai: bản vừa ghi không bị dọn mất', () async {
      final v = await filled(), backup = BackupService(v, await Settings.load(dir));
      addTearDown(backup.dispose);
      await v.setLocal(BackupService.passwordKey, 'mật khẩu sao lưu');
      final first = await backup.run();
      for (var i = 1; i <= 10; i++) {
        first.copySync(first.path.replaceFirst(RegExp(r'\d{8}'), '209901${'$i'.padLeft(2, '0')}'));
      }
      expect((await backup.run()).existsSync(), isTrue);
      expect(await BackupService.list(backup.folder), hasLength(10));
    });
  });

  test('đổi mật khẩu hai lần, lần đầu tới được máy chủ mà chưa kịp lưu: vẫn mở được', () async {
    final v = await filled(), sync = SyncService(v), cloud = Directory('${dir.path}/cloud')..createSync();
    addTearDown(sync.dispose);
    await sync.connect({'provider': 'folder', 'path': cloud.path}, 'mật khẩu 0');
    // Trên đám mây đã là mật khẩu 1, máy này vẫn ghi mật khẩu 0.
    await syncOnce(store: FolderStore(cloud.path), local: v.everything, password: 'mật khẩu 0', newPassword: 'mật khẩu 1');
    await v.setLocal('pendingBackupPassword', 'mật khẩu 1');
    await sync.changePassword('mật khẩu 2');
    final (list, _) = await BackupEnvelope.decrypt((await FolderStore(cloud.path).read())!.bytes, 'mật khẩu 2');
    expect([list.length, sync.vault.localValue(BackupService.passwordKey), v.localValue('pendingBackupPassword')], [2, 'mật khẩu 2', null]);
  });

  test('ảnh tải dở báo là không đọc được', () async {
    final png = File('assets/mark.png').readAsBytesSync();
    for (final n in [9, 30, 60, 200, png.length ~/ 2]) {
      expect(await decodeQrImage(png.sublist(0, n)), isNull);
      await makeIcon(png.sublist(0, n));
    }
    for (final head in [[0xFF, 0xD8, 0xFF, 0xE0, 0, 16], [0x42, 0x4D, 1, 0], 'GIF89a'.codeUnits, [...'RIFF'.codeUnits, 1, 0, 0, 0, ...'WEBPVP8 '.codeUnits]]) {
      expect(await decodeQrImage(Uint8List.fromList(head)), isNull);
      expect(await makeIcon(Uint8List.fromList(head)), isNull);
    }
    expect(iconBytes('png:@@'), isNull);
  });

  test('mã QR dày bị che một phần báo là không thấy mã, không im lặng', () async {
    final im = img.decodePng(await qrPng('x' * 400))!.convert(numChannels: 3), r = Random(159);
    for (var k = 0; k < 8; k++) {
      final x = r.nextInt(im.width), y = r.nextInt(im.height), w = r.nextInt(im.width ~/ 6), v = r.nextBool() ? 0 : 255;
      img.fillRect(im, x1: x, y1: y, x2: x + w, y2: y + w, color: img.ColorRgb8(v, v, v));
    }
    expect(await decodeQrImage(img.encodePng(im)), isNull);
  });

  group('giao diện', () {
    late Vault vault;
    late Settings settings;

    /// Tệp và phép tính khoá chạy thật, nên phải xen giờ thật vào giữa các nhịp vẽ.
    Future<void> settle(WidgetTester t, [int rounds = 12]) async {
      var saved = false;
      unawaited(vault.saved.then((_) => saved = true));
      // Đĩa chậm thì chờ thêm, nhưng vẫn phải vẽ: kho ghi trong cùng luồng với đồng hồ giả.
      for (var i = 0, after = 0; after < rounds && i < 400; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
        await t.pump(const Duration(milliseconds: 100));
        if (saved) after++;
      }
    }

    Future<void> start(WidgetTester t, List<Account> items, {bool lock = false}) async {
      await t.runAsync(() async {
        settings = await Settings.load(dir)
          ..language = 'vi'
          ..hideBackupHint = true;
        vault = await filled(items);
        if (lock) await vault.setLock(password: 'mậtkhẩu1', deviceAuth: false);
      });
      await t.pumpWidget(AuthenticatorApp(device: device, vault: vault, settings: settings));
      await settle(t);
    }

    Future<void> finish(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(minutes: 1));
      await settle(t, 3);
    }

    testWidgets('sửa tên không làm mất mã dự phòng, không bỏ ẩn, không lùi bộ đếm', (t) async {
      await start(t, [acc('GitHub', 1, OtpType.hotp).copyWith(recovery: const [RecoveryCode('abc'), RecoveryCode('def', used: true)], hidden: true)]);
      final old = vault.accounts.single;
      unawaited(t.element(find.byType(HomePage)).push<void>(EditPage(account: old)));
      await settle(t);
      // Trong lúc trang sửa đang mở, một mã nữa được dùng.
      await t.runAsync(() => vault.edit([old], (a) => a.copyWith(counter: 7)));
      await t.enterText(find.widgetWithText(TextFormField, 'GitHub'), 'GitHub Việt');
      await t.tap(find.widgetWithText(TextButton, 'Lưu'));
      await settle(t);
      final a = vault.accounts.single;
      expect([a.issuer, a.recovery.length, a.hidden, a.counter], ['GitHub Việt', 2, true, 7]);
      await finish(t);
    });

    testWidgets('xoá trống chu kỳ rồi đổi loại mã: nút Lưu vẫn chạy', (t) async {
      await start(t, []);
      unawaited(t.element(find.byType(HomePage)).push<void>(const EditPage()));
      await settle(t);
      final state = find.byType(EditPage);
      await t.enterText(find.widgetWithText(TextFormField, 'Dịch vụ').first, 'Ngân hàng');
      await t.enterText(find.byType(TextFormField).at(2), 'JBSWY3DPEHPK3PXP');
      await t.ensureVisible(find.byType(ExpansionTile));
      await t.tap(find.byType(ExpansionTile));
      await settle(t);
      await t.ensureVisible(find.widgetWithText(TextFormField, '30'));
      await t.enterText(find.widgetWithText(TextFormField, '30'), '');
      final type = t.widget<DropdownButton<OtpType>>(find.byType(DropdownButton<OtpType>));
      type.onChanged!(OtpType.hotp);
      await settle(t);
      await t.tap(find.widgetWithText(TextButton, 'Lưu'));
      await settle(t);
      expect(state, findsNothing);
      expect(vault.accounts.single.type, OtpType.hotp);
      await finish(t);
    });

    testWidgets('sửa khoá gõ sai cho đúng thì hết báo sai ngay', (t) async {
      await start(t, []);
      unawaited(t.element(find.byType(HomePage)).push<void>(const EditPage()));
      await settle(t);
      final secret = find.byType(TextFormField).at(2);
      await t.enterText(secret, 'sai!');
      await t.tap(find.widgetWithText(TextButton, 'Lưu'));
      await settle(t);
      expect(find.textContaining('Khoá không đúng'), findsOneWidget);
      await t.enterText(secret, 'JBSWY3DPEHPK3PXP');
      await settle(t);
      expect(find.textContaining('Khoá không đúng'), findsNothing);
      await finish(t);
    });

    testWidgets('khoá thì thông báo kèm nút Hoàn tác biến mất', (t) async {
      await start(t, [acc('GitHub')], lock: true);
      t.element(find.byType(HomePage)).toast('Đã xoá GitHub', action: SnackBarAction(label: 'Hoàn tác', onPressed: () {}));
      await settle(t);
      expect(find.text('Hoàn tác'), findsOneWidget);
      await t.runAsync(vault.lock);
      await settle(t);
      expect(find.textContaining('GitHub'), findsNothing);
      await finish(t);
    });

    testWidgets('đang gõ phím hay lăn chuột thì không tự khoá', (t) async {
      var now = DateTime(2026, 1, 1, 12);
      Elapsed.clock = () => now;
      addTearDown(() => Elapsed.clock = DateTime.now);
      await start(t, [acc('GitHub')], lock: true);
      final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(const Offset(200, 300));
      for (var i = 0; i < 6; i++) {
        now = now.add(const Duration(seconds: 40));
        i.isEven ? await t.sendKeyEvent(LogicalKeyboardKey.shiftLeft) : await t.sendEventToBinding(mouse.scroll(const Offset(0, 10)));
        await t.pump(const Duration(seconds: 5));
      }
      expect(vault.status, VaultStatus.unlocked);
      now = now.add(const Duration(minutes: 2));
      await t.pump(const Duration(seconds: 5));
      await settle(t);
      expect(vault.status, VaultStatus.locked);
      await finish(t);
    });
  });
}
