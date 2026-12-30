import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/src/data/activity.dart';
import 'package:hitechcloud_2fa/src/data/backup.dart';
import 'package:hitechcloud_2fa/src/data/print_sheet.dart';
import 'package:hitechcloud_2fa/src/data/settings.dart';
import 'package:hitechcloud_2fa/src/data/sync.dart';
import 'package:hitechcloud_2fa/src/data/vault.dart';
import 'package:hitechcloud_2fa/src/platform/qr_image.dart';
import 'package:path/path.dart' as p;

import 'fake_device.dart';

const pw = 'mật khẩu sao lưu';
Account acc(String issuer, [int seed = 1]) =>
    Account(issuer: issuer, name: 'an', secret: Uint8List.fromList([seed, 2, 3, 4, 5, 6, 7, 8, 9, 10]));

void main() {
  late Directory dir;
  late Vault v;
  late Settings settings;
  late BackupService backup;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('htc2fa');
    v = Vault(FakeDevice(dir), dir);
    await v.init();
    await v.create();
    settings = await Settings.load(dir);
    backup = BackupService(v, settings);
  });
  tearDown(() {
    backup.dispose();
    dir.deleteSync(recursive: true);
  });

  String old(int days, [String mark = '']) => BackupService.fileName(DateTime.now().subtract(Duration(days: days)), mark.isEmpty ? null : mark);
  Future<List<String>> names() async => [for (final f in await BackupService.list(backup.folder)) p.basename(f.path)];

  test('dọn bản cũ: giữ đúng số bản đã chọn, và luôn giữ bản đầy đủ nhất trong 90 ngày', () async {
    await v.setLocal(BackupService.passwordKey, pw);
    await v.add([acc('A'), acc('B', 2), acc('C', 3)]);
    settings
      ..backupKeep = 5
      // Lịch tự động không chen vào giữa các bước dưới đây khi máy chạy chậm.
      ..backupDays = 7;
    await backup.run();
    final mark = v.localValue('backupMark')! as String;
    // Bản 40 ngày trước có 3 tài khoản, sau đó người dùng lỡ xoá còn 1.
    final full = old(40, mark), state = v.localValue('backupState')! as Map;
    for (var d = 1; d <= 9; d++) {
      File(p.join(backup.folder.path, old(d, mark))).writeAsStringSync('x');
    }
    File(p.join(backup.folder.path, full)).writeAsStringSync('đầy đủ');
    await v.setLocal('backupState', {...state, 'counts': {full: 3}});
    await v.deleteForever(v.accounts.skip(1).toList());
    await backup.run();
    expect(await names(), [old(0, mark), for (var d = 1; d <= 4; d++) old(d, mark), full]);
    expect([backup.countOf(old(0, mark)), backup.countOf(full)], [1, 3]);
  });

  test('ghi lỗi thì bản cũ còn nguyên', () async {
    await v.setLocal(BackupService.passwordKey, pw);
    await v.add([acc('A')]);
    final f = await backup.run(), before = f.readAsBytesSync();
    // Tên tệp tạm bị một thư mục chiếm chỗ nên không ghi được.
    Directory('${f.path}.tmp').createSync();
    await v.add([acc('B', 2)]);
    await expectLater(backup.run(), throwsA(isA<FileSystemException>()));
    expect(f.readAsBytesSync(), before);
  });

  test('thư mục thứ hai: nhận cùng một bản, rút ổ ra thì bản chính vẫn được ghi và không tự tạo thư mục', () async {
    await v.setLocal(BackupService.passwordKey, pw);
    await v.add([acc('A')]);
    final usb = Directory(p.join(dir.path, 'usb'))..createSync();
    settings.backupFolder2 = usb.path;
    final f = await backup.run();
    expect(File(p.join(usb.path, p.basename(f.path))).readAsBytesSync(), f.readAsBytesSync());
    expect([backup.secondError.value, settings.lastBackup2 > 0], [null, true]);
    usb.deleteSync(recursive: true);
    await v.add([acc('B', 2)]);
    final g = await backup.run();
    expect((await BackupEnvelope.decrypt(g.readAsBytesSync(), pw)).$1, hasLength(2));
    expect([backup.error.value, backup.secondError.value, usb.existsSync()], [null, isA<RemoteException>(), false]);
  });

  test('tự sao lưu khi có thay đổi, chép mã không làm ghi lại tệp', () async {
    await v.setLocal(BackupService.passwordKey, pw);
    await v.add([acc('A')]);
    await Future<void>.delayed(const Duration(seconds: 7));
    final f = (await BackupService.list(backup.folder)).single, bytes = f.readAsBytesSync();
    await v.markUsed(v.accounts.single);
    await Future<void>.delayed(const Duration(seconds: 5));
    expect(f.readAsBytesSync(), bytes);
    // Đổi sang mỗi tuần: có thay đổi cũng chờ tới lượt.
    backup.setSchedule(7);
    await v.add([acc('B', 2)]);
    await Future<void>.delayed(const Duration(seconds: 5));
    expect(f.readAsBytesSync(), bytes);
    // Tới hạn thì ghi.
    settings.lastBackup = DateTime.now().subtract(const Duration(days: 8)).millisecondsSinceEpoch;
    backup.setSchedule(7);
    await Future<void>.delayed(const Duration(seconds: 7));
    expect((await BackupEnvelope.decrypt(f.readAsBytesSync(), pw)).$1, hasLength(2));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('lời nhắc: đúng lúc, hoãn được, tắt được, không nhắc bản sao khi đang đồng bộ', () async {
    int ago(int d) => DateTime.now().subtract(Duration(days: d)).millisecondsSinceEpoch;
    await v.add([acc('A')]);
    expect(backup.reminder, isNull, reason: 'chưa bật sao lưu');
    await v.setLocal(BackupService.passwordKey, pw);
    expect(backup.reminder, isNull, reason: 'mới bật thì chưa nhắc');
    settings.passwordKnown = ago(91);
    expect(backup.reminder, Reminder.password);
    backup.snooze();
    expect(backup.reminder, isNull);
    settings.remindSnooze = 0;
    backup.remembered();
    settings.remindFrom = ago(200);
    settings.lastExport = ago(100);
    expect(backup.reminder, Reminder.copy);
    settings.copyRemind = 0;
    expect(backup.reminder, isNull);
    settings.copyRemind = 90;
    await v.setLocal('sync', {'provider': 'folder'});
    expect(backup.reminder, isNull);
  });

  test('khôi phục từng mục: chọn bản cũ thì bản cũ thắng, mục không chọn giữ nguyên', () async {
    await v.add([acc('A'), acc('B', 2), acc('C', 3)]);
    final saved = v.accounts;
    await v.updateAll([for (final a in v.accounts) a.copyWith(issuer: '${a.issuer} mới')]);
    await v.deleteForever([v.accounts.last]);
    final diff = compareBackup(v.everything, saved);
    expect([for (final e in diff) e.diff], [BackupDiff.older, BackupDiff.older, BackupDiff.missing]);
    await v.restore([diff.first.chosen, diff.last.chosen]);
    expect({for (final a in v.accounts) a.issuer}, {'A', 'B mới', 'C'});
  });

  group('đồng bộ', () {
    late SyncService sync;
    late Directory cloud;
    setUp(() async {
      sync = SyncService(v);
      cloud = Directory(p.join(dir.path, 'cloud'))..createSync();
      await v.add([acc('A')]);
      await sync.connect({'provider': 'folder', 'path': cloud.path}, pw);
    });
    tearDown(() => sync.dispose());
    Uint8List remote() => File(p.join(cloud.path, remoteFileName)).readAsBytesSync();

    test('tạm dừng: thay đổi không tự gửi đi, bấm tay vẫn chạy, bật lại thì chạy ngay', () async {
      await sync.setOptions(paused: true);
      final before = remote();
      await v.add([acc('B', 2)]);
      await Future<void>.delayed(const Duration(seconds: 6));
      expect(remote(), before);
      await sync.auto();
      expect(remote(), before);
      await sync.run();
      expect(remote(), isNot(before));
      expect(sync.config, isNot(contains('paused')), reason: 'cấu hình này gửi sang máy khác khi ghép nối');
      await v.add([acc('C', 3)]);
      await sync.setOptions(paused: false);
      await Future<void>.delayed(const Duration(seconds: 6));
      expect((await BackupEnvelope.decrypt(remote(), pw)).$1, hasLength(3));
    }, timeout: const Timeout(Duration(minutes: 1)));

    test('đồng bộ theo giờ: chưa tới lượt thì chờ, đồng hồ lùi thì không kẹt', () async {
      await sync.setOptions(every: 60);
      final before = remote();
      await v.add([acc('B', 2)]);
      await sync.auto();
      expect(remote(), before);
      await v.setLocal('syncOptions', {...v.localValue('syncOptions')! as Map, 'last': DateTime.now().add(const Duration(days: 2)).millisecondsSinceEpoch});
      await sync.auto();
      expect(remote(), isNot(before));
    });

    test('lịch sử: gộp các lần không có gì mới và lỗi lặp lại; ngắt kết nối thì xoá', () async {
      await sync.run();
      await sync.run();
      expect([sync.log.first.times, sync.log.first.pushed, sync.log.last.pushed], [2, false, true]);
      cloud.deleteSync(recursive: true);
      await sync.run();
      await sync.run();
      expect([sync.state, sync.log.first.times, sync.log.first.error], [SyncState.failed, 2, contains(cloud.path)]);
      expect(sync.lastSync, isNotNull);
      await sync.disconnect();
      expect([sync.log, sync.lastSync, sync.paused], [isEmpty, null, false]);
    });
  });

  test('thử máy chủ WebDAV: dọn tệp nháp, báo dữ liệu có sẵn, bắt máy chủ trả sai nội dung', () async {
    final files = <String, List<int>>{};
    var broken = false;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((r) async {
      final path = r.uri.path, body = await r.fold(<int>[], (a, b) => a..addAll(b));
      r.response.statusCode = switch (r.method) {
        'MKCOL' => 201,
        'PUT' => () {
            files[path] = broken ? [1] : body;
            return 201;
          }(),
        'DELETE' => files.remove(path) == null ? 404 : 204,
        _ => files.containsKey(path) ? 200 : 404,
      };
      if (r.method == 'GET' && files[path] != null) r.response.add(files[path]!);
      await r.response.close();
    });
    final sync = SyncService(v);
    addTearDown(sync.dispose);
    final config = {'provider': 'webdav', 'url': 'http://127.0.0.1:${server.port}/2FA', 'user': 'an', 'password': 'x'};
    expect(await sync.test(config), isFalse);
    expect(files, isEmpty);
    files['/2FA/$remoteFileName'] = [1, 2, 3];
    expect(await sync.test(config), isTrue);
    expect(files.keys, ['/2FA/$remoteFileName']);
    broken = true;
    await expectLater(sync.test(config), throwsA(isA<RemoteException>()));
    expect(files, {'/2FA/$remoteFileName': [1, 2, 3]});
    expect(sync.enabled, isFalse, reason: 'thử không phải là kết nối');
  });

  test('ZIP ảnh QR: mỗi tài khoản một ảnh quét được, tên tệp hợp lệ', () async {
    final list = [acc('A/B: "c"'), acc('Zalo', 2), acc('Zalo', 2)];
    final zip = buildQrZip(list), text = latin1.decode(zip);
    expect([for (final n in ['1 A_B_ _c_ - an.png', '2 Zalo - an.png', '3 Zalo - an.png']) text.contains(n)], everyElement(isTrue));
    // Tệp trong ZIP không nén nên cắt thẳng ảnh đầu tiên ra được.
    final start = text.indexOf('\x89PNG'), end = text.indexOf('IEND', start) + 8;
    final back = parseOtpAuth((await decodeQrImage(Uint8List.sublistView(zip, start, end)))!);
    expect(back.secret, list.first.secret);
  });

  test('phiếu khẩn cấp: chỉ có mật khẩu khi người dùng chọn, không cho chèn HTML', () {
    String kit({String? password}) => buildKit(
        title: 'Phiếu', date: 'hôm nay', steps: ('Cách', ['1']), places: ('Nơi', ['/tmp/<x>']), password: ('Mật khẩu', password), services: ('Dịch vụ', ['<b>Ngân hàng</b>', 'Zalo', 'Zalo']), note: 'Ghi chú');
    expect(kit(), allOf(contains('&lt;b&gt;'), isNot(contains('<b>')), isNot(contains(pw))));
    expect('<li>Zalo</li>'.allMatches(kit()), hasLength(1));
    expect(kit(password: pw), contains(pw));
  });

  test('nhật ký ra CSV: ô không chạy được như công thức', () {
    final csv = Activity.toTable([(DateTime(2026, 1, 2, 3, 4, 5), Event.qrShown, '=HYPERLINK("x")'), (DateTime(2026), Event.kit, 'a, b')]);
    expect(csv, 'Time,Event,Detail\r\n2026-01-02T03:04:05,qrShown,"\'=HYPERLINK(""x"")"\r\n2026-01-01T00:00:00,kit,"a, b"\r\n');
  });
}
