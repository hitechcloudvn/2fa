import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/src/data/activity.dart';
import 'package:hitechcloud_2fa/src/data/pairing.dart';
import 'package:hitechcloud_2fa/src/data/settings.dart';
import 'package:hitechcloud_2fa/src/data/sync.dart';
import 'package:hitechcloud_2fa/src/data/vault.dart';
import 'package:hitechcloud_2fa/src/ui/common.dart';

import 'fake_device.dart';

Account acc(String issuer, int seed) =>
    Account(issuer: issuer, name: 'an', secret: Uint8List.fromList([seed, 2, 3, 4, 5, 6, 7, 8, 9, 10]));

/// Một máy giả với kho và dịch vụ đồng bộ thật.
class Machine {
  Machine._(this.dir, this.vault) : sync = SyncService(vault);
  final Directory dir;
  final Vault vault;
  final SyncService sync;

  static Future<Machine> create(List<Account> accounts) async {
    final dir = Directory.systemTemp.createTempSync('htc2fa'), vault = Vault(FakeDevice(dir), dir);
    await vault.init();
    final m = Machine._(dir, vault);
    await vault.create();
    if (accounts.isNotEmpty) await vault.add(accounts);
    return m;
  }

  List<String> get names => [for (final a in vault.accounts) a.issuer]..sort();

  void close() {
    sync.dispose();
    dir.deleteSync(recursive: true);
  }
}

Future<void> until(bool Function() ok) async {
  for (var i = 0; i < 150 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  expect(ok(), isTrue);
}

void main() {
  test('trạm đồng bộ trên máy tính: sửa ở một máy thì máy kia đổi theo ngay, cả hai chiều', () async {
    final pc = await Machine.create([acc('GitHub', 1)]), phone = await Machine.create([acc('Google', 2)]);
    addTearDown(pc.close);
    addTearDown(phone.close);
    await pc.sync.connect({...RelayStore.newGroup(''), 'provider': 'hub'}, 'mật khẩu sao lưu');
    // Điện thoại nhận cấu hình như khi ghép nối, chỉ thay địa chỉ để kiểm thử không phụ thuộc mạng.
    final config = {...pc.sync.config!, 'provider': 'relay', 'url': 'http://127.0.0.1:${SyncService.hubPort}'};
    await phone.sync.connect(config, 'mật khẩu sao lưu');
    await until(() => pc.names.length == 2 && phone.names.length == 2);
    await phone.vault.add([acc('Zalo', 3)]);
    await until(() => pc.names.contains('Zalo'));
    await pc.vault.deleteForever([pc.vault.accounts.firstWhere((a) => a.issuer == 'Google')]);
    await until(() => !phone.names.contains('Google'));
    expect([pc.names, phone.names], [['GitHub', 'Zalo'], ['GitHub', 'Zalo']]);
    await pc.sync.disconnect();
    expect(pc.sync.enabled, isFalse);
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('gộp hai máy: khoá trùng không thành hai bản, gửi lẻ không lặp', () async {
    final m = await Machine.create([acc('GitHub cũ', 1), acc('Google', 2)]);
    addTearDown(m.close);
    expect(await receiveAccounts(m.vault, PairingPayload([acc('GitHub', 1), acc('Zalo', 3)]), 'Máy A'), 2);
    expect(m.names, ['GitHub', 'Google', 'Zalo']);
    expect(m.vault.everything.where((a) => a.inTrash).single.issuer, 'GitHub cũ');
    expect(await receiveAccounts(m.vault, PairingPayload([acc('Zalo', 3)], oneWay: true), 'Máy A'), 0);
    expect(m.vault.activity.first.$2, Event.paired);
  });

  test('gộp hai chiều: khoá trùng còn đúng một bản ở cả hai máy, kể cả khi ghép với bản cũ', () async {
    for (final old in [false, true]) {
      final host = await Machine.create([acc('GitHub', 1), acc('Google', 2)]), guest = await Machine.create([acc('GitHub', 1), acc('Zalo', 3)]);
      addTearDown(host.close);
      addTearDown(guest.close);
      final sent = host.vault.everything, before = guest.vault.everything;
      await receiveAccounts(guest.vault, PairingPayload(sent), 'máy mời');
      // Bản trước 1.5.0 gửi danh sách lấy từ trước khi gộp.
      await receiveAccounts(host.vault, PairingPayload(old ? before : guest.vault.everything), 'máy khách', host: true);
      for (final (a, b) in [(host, guest), (guest, host), (host, guest)]) {
        await a.vault.applySync(b.vault.everything);
      }
      final keep = sent.first.id;
      for (final m in [host, guest]) {
        expect(m.names, ['GitHub', 'Google', 'Zalo'], reason: 'bản cũ: $old');
        expect(m.vault.accounts.firstWhere((a) => a.issuer == 'GitHub').id, keep);
      }
    }
  });

  test('cách giữ đồng bộ theo từng tình huống', () async {
    final m = await Machine.create(const []);
    addTearDown(m.close);
    expect(keepInSyncMode(m.sync, 'https://relay.example'), KeepInSync.relay);
    expect(keepInSyncMode(m.sync, ''), KeepInSync.hub);
    await m.vault.setLocal('sync', {'provider': 'webdav'});
    expect(keepInSyncMode(m.sync, ''), KeepInSync.existing);
    await m.vault.setLocal('sync', {'provider': 'google'});
    expect(keepInSyncMode(m.sync, ''), KeepInSync.unavailable);
  });

  test('không nhận cấu hình đồng bộ lạ từ máy kia', () {
    expect(acceptableConfig(RelayStore.newGroup('https://relay.example')), isTrue);
    expect(acceptableConfig(RelayStore.newGroup('http://192.168.1.5:47261')), isTrue);
    for (final bad in [
      {'provider': 'folder', 'path': '/home/an'},
      {'provider': 'relay', 'url': 'http://relay.example'},
      {'provider': 's3', 'endpoint': 'http://s3.example'},
      {'provider': 'google', 'token': <String, Object?>{}},
      <String, Object?>{},
    ]) {
      expect(acceptableConfig(bad), isFalse, reason: '$bad');
    }
  });

  test('sai mật khẩu 10 lần thì xoá kho, chỉ khi người dùng đã bật', () async {
    final m = await Machine.create([acc('GitHub', 1)]), s = await Settings.load(m.dir);
    addTearDown(m.close);
    await m.vault.setLock(password: 'mậtkhẩu1', deviceAuth: false);
    for (var i = 0; i < 12; i++) {
      expect(await countFailure(m.vault, s), isFalse);
    }
    s
      ..passwordAccepted()
      ..wipeAfterFailures = true;
    for (var i = 1; i < Settings.wipeLimit; i++) {
      expect(await countFailure(m.vault, s), isFalse);
    }
    expect(await countFailure(m.vault, s), isTrue);
    expect([m.vault.status, m.vault.accounts, s.failures], [VaultStatus.setup, isEmpty, 0]);
  });
}
