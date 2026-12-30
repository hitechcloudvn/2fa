import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/src/data/backup.dart';
import 'package:hitechcloud_2fa/src/data/quick.dart';
import 'package:hitechcloud_2fa/src/data/settings.dart';
import 'package:hitechcloud_2fa/src/data/sync.dart';
import 'package:hitechcloud_2fa/src/data/vault.dart';
import 'package:hitechcloud_2fa/src/platform/icon_image.dart';
import 'package:hitechcloud_2fa/src/platform/ios_key.dart';
import 'package:hitechcloud_2fa/src/platform/qr_image.dart';
import 'package:hitechcloud_2fa/src/ui/service_icon.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:zxing2/qrcode.dart';

import 'fake_device.dart';

Account acc(String issuer, [int seed = 1]) =>
    Account(issuer: issuer, name: 'an@hitechcloud.vn', secret: Uint8List.fromList([seed, 2, 3, 4, 5, 6, 7, 8, 9, 10]));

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

  test('tạo, thêm, đóng và mở lại; tệp trên đĩa không lộ tên tài khoản', () async {
    final v = await reopen();
    expect(v.status, VaultStatus.setup);
    await v.create();
    await v.add([acc('GitHub'), acc('Google', 2)]);
    expect(File('${dir.path}/vault.json').readAsStringSync(), isNot(contains('GitHub')));
    final w = await reopen();
    expect(w.status, VaultStatus.unlocked);
    expect(w.accounts.map((a) => a.issuer), ['GitHub', 'Google']);
  });

  test('đặt mật khẩu thì gỡ khoá khỏi máy, bỏ mật khẩu thì trả lại', () async {
    final v = await reopen();
    await v.create();
    await v.add([acc('GitHub')]);
    await v.setLock(password: 'mậtkhẩu1', deviceAuth: false);
    expect(device.key, isNull);
    final w = await reopen();
    expect([w.status, w.accounts], [VaultStatus.locked, isEmpty]);
    await expectLater(w.unlockWithPassword('sai'), throwsA(isA<WrongPasswordException>()));
    await w.unlockWithPassword('mậtkhẩu1');
    expect(w.accounts, hasLength(1));
    await w.lock();
    expect([w.status, w.accounts], [VaultStatus.locked, isEmpty]);
    await w.unlockWithPassword('mậtkhẩu1');
    await w.setLock(password: null, deviceAuth: false);
    expect((await reopen()).status, VaultStatus.unlocked);
  });

  test('mở bằng khoá của máy, kèm hoặc không kèm mật khẩu', () async {
    final v = await reopen();
    await v.create();
    await v.add([acc('GitHub')]);
    await v.setLock(password: null, deviceAuth: true);
    final w = await reopen();
    expect(w.status, VaultStatus.locked);
    device.authResult = false;
    expect(await w.unlockWithDevice(''), isFalse);
    expect(w.accounts, isEmpty);
    device.authResult = true;
    expect(await w.unlockWithDevice(''), isTrue);
    await w.setLock(password: 'mậtkhẩu1', deviceAuth: true);
    final x = await reopen();
    await x.unlockWithPassword('mậtkhẩu1');
    expect(x.accounts, hasLength(1));
    // Tắt khoá của máy nhưng giữ mật khẩu.
    await x.setLock(password: '', deviceAuth: false);
    expect([device.key, (await reopen()).hasPassword], [null, true]);
  });

  test('máy không có kho khoá thì phải dùng mật khẩu', () async {
    device.keystoreWorks = false;
    final v = await reopen();
    await expectLater(v.create(), throwsException);
    expect(v.status, VaultStatus.setup);
    await v.create(password: 'mậtkhẩu1');
    await v.add([acc('GitHub')]);
    await expectLater(v.setLock(password: null, deviceAuth: false), throwsException);
    expect(v.hasPassword, isTrue, reason: 'bỏ mật khẩu không thành thì vẫn còn mật khẩu');
    final w = await reopen();
    await w.unlockWithPassword('mậtkhẩu1');
    expect(w.accounts, hasLength(1));
  });

  test('cài lại mất khoá: báo mất, không xoá tệp cũ, khôi phục được từ bản sao lưu tự động', () async {
    final v = await reopen();
    final settings = await Settings.load(dir);
    final backup = BackupService(v, settings);
    await v.create();
    await v.add([acc('GitHub'), acc('Google', 2)]);
    await v.setLocal(BackupService.passwordKey, 'mật khẩu sao lưu');
    final file = await backup.run();
    backup.dispose();
    device.key = null;

    final w = await reopen();
    expect(w.status, VaultStatus.lost);
    final found = await BackupService.list(BackupService.defaultFolder(dir));
    expect(found.single.path, file.path);
    final (accounts, _) = await BackupEnvelope.decrypt(await found.single.readAsBytes(), 'mật khẩu sao lưu');
    await w.create();
    await w.restore(accounts);
    expect(w.accounts, hasLength(2));
    expect(dir.listSync().where((f) => f.path.contains('.lost-')), hasLength(1));
  });

  test('khôi phục: làm sống lại mục đã xoá, không đè bản mới hơn', () async {
    final v = await reopen();
    await v.create();
    await v.add([acc('A'), acc('B', 2)]);
    final old = v.accounts;
    await v.deleteForever([old[0]]);
    await v.update(old[1].copyWith(issuer: 'B mới'));
    await v.restore(old);
    expect(v.accounts.map((a) => a.issuer).toSet(), {'A', 'B mới'});
  });

  test('sao lưu tự động chỉ giữ 10 ngày gần nhất và không đụng tệp lạ', () async {
    final v = await reopen();
    await v.create();
    await v.setLocal(BackupService.passwordKey, 'mật khẩu sao lưu');
    final backup = BackupService(v, await Settings.load(dir));
    final folder = backup.folder..createSync();
    for (var i = 1; i <= 15; i++) {
      File('${folder.path}/hitechcloud-2fa-202001${'$i'.padLeft(2, '0')}.htc2fa').writeAsStringSync('x');
    }
    File('${folder.path}/của tôi.txt').writeAsStringSync('x');
    await backup.run();
    expect(folder.listSync(), hasLength(11));
    expect(File('${folder.path}/của tôi.txt').existsSync(), isTrue);
    backup.dispose();
  });

  test('hai máy đồng bộ qua thư mục chung, kể cả xoá và đổi mật khẩu', () async {
    final cloud = Directory('${dir.path}/cloud')..createSync();
    final config = {'provider': 'folder', 'path': cloud.path};
    Future<(Vault, SyncService)> machine(String name) async {
      final d = Directory('${dir.path}/$name')..createSync();
      final v = Vault(FakeDevice(d), d);
      await v.init();
      await v.create();
      final s = SyncService(v);
      addTearDown(s.dispose);
      return (v, s);
    }

    final (v1, s1) = await machine('a');
    final (v2, s2) = await machine('b');
    await v1.add([acc('GitHub'), acc('Google', 2)]);
    await s1.connect(config, 'mật khẩu 1');
    await expectLater(s2.connect(config, 'sai'), throwsA(isA<WrongPasswordException>()));
    expect(s2.enabled, isFalse);
    await s2.connect(config, 'mật khẩu 1');
    expect(v2.accounts, hasLength(2));

    await v2.moveToTrash([v2.accounts.first]);
    await s2.run();
    await s1.run();
    expect([v1.accounts.length, v1.trash.length], [1, 1]);

    await s1.changePassword('mật khẩu 2');
    await s2.run();
    // Máy chậm thì lượt hẹn sẵn chen vào trước, và lượt vừa gọi được xếp chạy tiếp theo.
    while (s2.state == SyncState.running) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect([s2.state, s2.error], [SyncState.failed, isA<WrongPasswordException>()]);
  });

  test('đọc mã QR từ ảnh: thường, đảo màu, nằm trong ảnh lớn, không có mã', () async {
    const text = 'otpauth://totp/HiTechCloud:an?secret=JBSWY3DPEHPK3PXP&issuer=HiTechCloud';
    final m = Encoder.encode(text, ErrorCorrectionLevel.m).matrix!;
    img.Image render(int scale, {int w = 0, int h = 0, bool invert = false}) {
      final size = (m.width + 8) * scale;
      final im = img.Image(width: w == 0 ? size : w, height: h == 0 ? size : h);
      img.fill(im, color: invert ? img.ColorRgb8(0, 0, 0) : img.ColorRgb8(255, 255, 255));
      for (var y = 0; y < m.height; y++) {
        for (var x = 0; x < m.width; x++) {
          if (m.get(x, y) == 0) continue;
          final ox = (im.width - size) ~/ 2 + (x + 4) * scale, oy = (im.height - size) ~/ 2 + (y + 4) * scale;
          img.fillRect(im, x1: ox, y1: oy, x2: ox + scale - 1, y2: oy + scale - 1,
              color: invert ? img.ColorRgb8(255, 255, 255) : img.ColorRgb8(0, 0, 0));
        }
      }
      return im;
    }

    expect(await decodeQrImage(img.encodePng(render(6))), text);
    expect(await decodeQrImage(img.encodePng(render(6, invert: true))), text);
    expect(await decodeQrImage(img.encodeJpg(render(5, w: 1920, h: 1080), quality: 80)), text);
    expect(await decodeQrImage(img.encodePng(img.Image(width: 300, height: 300))), isNull);
    expect(await decodeQrImage(Uint8List.fromList([1, 2, 3])), isNull);
  });

  test('đoán biểu tượng', () {
    expect(guessIcon('GitHub'), 'github');
    expect(guessIcon('Riot Games'), 'riotgames');
    expect(guessIcon('accounts.google.com'), 'google');
    expect(guessIcon('Ngân hàng ABC'), isNull);
    expect(isHiTechCloud('HiTechCloud VPN'), isTrue);
    expect(isHiTechCloud('vMonitor'), isTrue);
  });

  test('iOS: khoá nằm trong ngăn riêng của từng bản cài, không đụng ngăn chung', () async {
    // Vùng Keychain dùng chung của mọi ứng dụng ký cùng một chứng chỉ.
    final shared = <String?, String>{null: 'khoá cũ'};
    IosKey app(String bundle) => IosKey(bundle,
        read: (s) async => shared[s], write: (s, v) async => shared[s] = v, delete: (s) async => shared.remove(s));
    final first = app('vn.hitechcloud.authenticator'), clone = app('vn.hitechcloud.authenticator.hai');
    expect(await first.get(), 'khoá cũ', reason: 'bản 1.3.0 cất ở ngăn mặc định');
    await clone.set('khoá của bản nhân bản');
    // Ứng dụng khác dùng cùng thư viện dọn sạch ngăn mặc định.
    shared.remove(null);
    expect([await first.get(), await clone.get()], ['khoá cũ', 'khoá của bản nhân bản']);

    shared[null] = 'khoá cũ';
    await clone.remove();
    expect(shared, {null: 'khoá cũ', 'vn.hitechcloud.authenticator': 'khoá cũ'});
    // Đặt mật khẩu thì không được để sót bản nào của khoá.
    await first.remove();
    expect(shared, isEmpty);
  });

  test('iOS: bản nhân bản chỉ có mật khẩu không xoá khoá của bản khác ở ngăn mặc định', () async {
    final shared = <String?, String>{null: 'khoá của bản khác'};
    final clone = IosKey('hai', read: (s) async => shared[s], write: (s, v) async => shared[s] = v, delete: (s) async => shared.remove(s));
    await clone.remove();
    await clone.remove(known: 'khoá của mình');
    expect(shared, {null: 'khoá của bản khác'});
    // Kho cũ có mật khẩu mà khoá còn sót ở ngăn mặc định: mở được kho rồi thì biết chắc là của mình.
    await clone.remove(known: 'khoá của bản khác');
    expect(shared, isEmpty);
  });

  test('hai kho chung một thư mục sao lưu không đè nhau; bản cũ không mang dấu vẫn được dọn', () async {
    final folder = Directory(p.join(dir.path, 'chung'))..createSync();
    Future<BackupService> machine(String name, List<Account> items) async {
      final d = Directory(p.join(dir.path, name))..createSync(), v = Vault(FakeDevice(d), d);
      await v.init();
      await v.create();
      if (items.isNotEmpty) await v.add(items);
      await v.setLocal(BackupService.passwordKey, 'mật khẩu sao lưu');
      final s = await Settings.load(d)
        ..backupFolder = folder.path;
      return BackupService(v, s);
    }

    final a = await machine('a', [acc('GitHub')]), b = await machine('b', const []);
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    final first = await a.run(), second = await b.run();
    expect(first.path, isNot(second.path));
    expect((await a.run()).path, first.path, reason: 'cùng kho cùng ngày thì ghi lại tệp của mình');
    expect((await BackupEnvelope.decrypt(await first.readAsBytes(), 'mật khẩu sao lưu')).$1, hasLength(1));
    expect(await BackupService.list(folder), hasLength(2));
  });

  test('mở khoá khi còn thay đổi đang ghi thì vẫn thấy đủ', () async {
    final v = await reopen();
    await v.create(password: 'mậtkhẩu1');
    final big = 'x' * 15000;
    await v.add([for (var i = 0; i < 150; i++) acc('A$i', i).copyWith(note: big)]);
    for (var i = 0; i < 6; i++) {
      v.add([acc('Mới $i', 200 + i)]).ignore();
    }
    final locking = v.lock();
    await v.unlockWithPassword('mậtkhẩu1');
    await locking;
    expect(v.accounts, hasLength(156));
    await v.add([acc('Cuối', 250)]);
    expect((await (() async {
      final w = await reopen();
      await w.unlockWithPassword('mậtkhẩu1');
      return w;
    })()).accounts, hasLength(157));
  });

  test('biểu tượng trong tài khoản nhận về: chỉ nhận PNG nhỏ', () async {
    String icon(List<int> b) => 'png:${base64.encode(b)}';
    final good = await makeIcon(img.encodePng(img.Image(width: 300, height: 200)));
    expect(iconBytes(good), isNotNull);
    expect(iconBytes(icon(img.encodePng(img.Image(width: 600, height: 10)))), isNull);
    // JPEG có đoạn chú thích giả làm cỡ nhỏ ở đúng chỗ PNG ghi cỡ.
    final jpg = [0xFF, 0xD8, 0xFF, 0xFE, 0, 30, ...List.filled(12, 0), 0, 0, 0, 8, 0, 0, 0, 8, ...List.filled(20, 0)];
    expect(iconBytes(icon(jpg)), isNull);
  });

  test('lấy mã nhanh: ghim trước, hay dùng sau, không có tài khoản ẩn, khoá là rút khỏi khay', () async {
    final v = await reopen();
    await v.create(password: 'mậtkhẩu1');
    await v.add([
      acc('Ít', 1),
      acc('Hay', 2).copyWith(usageCount: 9),
      acc('Ghim', 3).copyWith(pinned: true),
      acc('Ẩn', 4).copyWith(hidden: true, pinned: true),
      for (var i = 0; i < 9; i++) acc('Khác $i', 10 + i),
    ]);
    final s = await Settings.load(dir);
    List<String>? tray, phone;
    final a = QuickAccess(v, s, tray: true, home: false, send: (x) async => tray = [for (final i in x) i.title]);
    final b = QuickAccess(v, s, tray: false, home: true, send: (x) async => phone = [for (final i in x) i.title]);
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    s.tray = true;
    expect(tray, hasLength(8));
    expect(tray!.take(3), ['Ghim (an@hitechcloud.vn)', 'Hay (an@hitechcloud.vn)', 'Ít (an@hitechcloud.vn)']);
    expect(phone ?? const [], isEmpty, reason: 'phải bật mới đưa tên ra màn hình chính');
    s.quickNames = true;
    expect(phone, tray);
    await v.lock();
    expect(tray, isEmpty);
    expect(phone, hasLength(8), reason: 'tiện ích vẫn dùng được khi khoá, chạm vào thì phải mở khoá');
    s.quickNames = false;
    expect(phone, isEmpty);
  });

  test('iOS: dời bản sao lưu sang thư mục thấy được trong ứng dụng Tệp', () async {
    final files = Directory(p.join(dir.path, 'Backups-thay-duoc')), old = Directory(p.join(dir.path, 'backups'))..createSync();
    addTearDown(() => BackupService.showIn(null, dir));
    File(p.join(old.path, BackupService.fileName(DateTime(2026, 12, 1)))).writeAsStringSync('a');
    await BackupService.showIn(files, dir);
    expect(BackupService.defaultFolder(dir).path, files.path);
    expect((await BackupService.list(files)).single.readAsStringSync(), 'a');
    expect(old.listSync(), isEmpty);
  });
}
