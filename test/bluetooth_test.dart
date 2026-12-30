import 'dart:async';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:bluetooth_low_energy/bluetooth_low_energy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/src/data/paired.dart';
import 'package:hitechcloud_2fa/src/data/pairing.dart';
import 'package:hitechcloud_2fa/src/platform/bluetooth.dart';

import 'devices_test.dart' show Machine, acc;
import 'fake_radio.dart';

Future<List<String>> noLan() async => const [];
const quick = Duration(milliseconds: 200);

/// Kho đủ lớn để phải chở bằng hàng trăm mẩu.
List<Account> many(String issuer, int n) => [for (var i = 0; i < n; i++) acc('$issuer $i', i).copyWith(note: 'ghi chú dài ' * 10)];

void main() {
  late Air air;
  setUp(() => air = Air());

  Future<(Invitation, PairingClient, PairingGuest, BluetoothGuest)> pair({Duration? returnLimit}) async {
    final i = await Invitation.open('', name: 'Máy A', radio: air.phone(), lan: noLan);
    addTearDown(i.close);
    final near = BluetoothGuest(air.phone(), searchLimit: const Duration(seconds: 2));
    addTearDown(near.close);
    final waiting = i.host.waitForGuest(const Duration(seconds: 20));
    final client = await PairingClient.connect(PairingOffer.parse('${i.host.offer}'), name: 'Máy B', device: 'ab' * 12, bluetooth: near.find);
    return (i, client, (await waiting)!, near);
  }

  test('không có mạng nào vẫn ghép được qua Bluetooth, dữ liệu lớn, đóng lời mời là tắt sóng', () async {
    final (i, client, guest, near) = await pair();
    expect([i.nearby, i.online, i.overBluetooth], [false, false, true]);
    expect([guest.name, guest.device, guest.code], ['Máy B', 'ab' * 12, client.code]);
    expect([guest.route, client.route], [PairingRoute.bluetooth, PairingRoute.bluetooth]);
    expect([guest.quantumSafe, client.quantumSafe], [true, true]);
    final seen = <double>[];
    near.progress.addListener(() => seen.add(near.progress.value!.ratio));
    final (fromB, fromA) = await (
      guest.exchange(PairingPayload(many('A', 200), device: 'cd' * 12)),
      client.receive().then((p) async {
        await client.send(PairingPayload(many('B', 150)));
        return p;
      }),
    ).wait;
    expect([fromA.accounts.length, fromA.device, fromB.accounts.length], [200, 'cd' * 12, 150]);
    expect(seen.first, lessThan(.1));
    expect(seen, contains(1.0));
    expect(air.longest, air.mtu - 3, reason: 'dùng hết cỡ mẩu đã thương lượng');
    await i.bluetooth.delivered.timeout(const Duration(seconds: 1));
    near.close();
    await i.close();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect([air.advertised, air.service, air.guests.any((g) => g.linked || g.scanning)], [null, null, false]);
  });

  test('mã phát ra không lộ mã số lời mời, và khác nhau ở mỗi lời mời', () async {
    final i = await Invitation.open('', radio: air.phone(), lan: noLan);
    addTearDown(i.close);
    final id = i.host.offer.id, sent = '${air.advertised}'.replaceAll('-', '');
    expect(sent, startsWith('7c1a5e012fa04c48'));
    for (var k = 0; k + 6 <= id.length; k++) {
      expect(sent.substring(16), isNot(contains(id.substring(k, k + 6))));
    }
    expect(await Bluetooth.serviceOf(id), air.advertised);
    expect(await Bluetooth.serviceOf('0' * 32), isNot(air.advertised));
  });

  test('gõ mã tay cũng tới được, tìm và kết nối dùng chung một đường', () async {
    final i = await Invitation.open('', name: 'Máy A', radio: air.phone(), lan: noLan);
    addTearDown(i.close);
    final near = BluetoothGuest(air.phone());
    addTearDown(near.close);
    final waiting = i.host.waitForGuest(const Duration(seconds: 20));
    final offer = await PairingClient.lookup(PairingCode.parse('${i.host.code}'), mine: const [], bluetooth: near.find);
    final client = await PairingClient.connect(offer, name: 'B', bluetooth: near.find);
    expect((await waiting)!.code, client.code);
    expect(air.guests.last.scans, 1);
  });

  test('nối hỏng thì thử lại; rớt sóng giữa chừng thì tự nối lại và không mất gói', () async {
    air = Air();
    final i = await Invitation.open('', name: 'Máy A', radio: air.phone(), lan: noLan);
    addTearDown(i.close);
    final phone = air.phone(), near = BluetoothGuest(phone);
    addTearDown(near.close);
    air.guests.last.failConnects = 2;
    final waiting = i.host.waitForGuest(const Duration(seconds: 20));
    final client = await PairingClient.connect(i.host.offer, name: 'B', bluetooth: near.find), guest = (await waiting)!;
    expect(air.guests.last.scans, 3);
    // Lần đầu rớt khi máy mời đang gửi, lần sau rớt khi máy khách đang gửi.
    air.cutAfter = 40;
    final sending = guest.exchange(PairingPayload(many('A', 60)));
    expect((await client.receive()).accounts.length, 60);
    air.cutAfter = 25;
    await client.send(PairingPayload(many('B', 60)));
    expect((await sending).accounts.length, 60);
    expect(air.guests.last.scans, 5);
  });

  test('máy khách bỏ đi hẳn thì máy mời báo lỗi, không chờ tới hết giờ', () async {
    final host = BluetoothHost(air.phone(), returnLimit: quick), id = 'ab' * 16;
    await host.open(id);
    addTearDown(host.close);
    final near = BluetoothGuest(air.phone());
    await near.find(id);
    await near.put('hello', Uint8List(40));
    expect(await host.take('hello'), hasLength(40));
    final waiting = host.take('data');
    near.close();
    await expectLater(waiting, throwsA(isA<RemoteException>()));
  });

  test('mỗi lúc một khách: khách thứ hai bị từ chối, kẻ chiếm chỗ mà không biết mã số thì bị mời ra', () async {
    final host = BluetoothHost(air.phone(), idleLimit: quick), id = 'ab' * 16;
    await host.open(id);
    addTearDown(host.close);
    await host.put('offer', Uint8List.fromList([1, 2, 3]));
    // Kẻ lạ thấy mã dịch vụ ngoài sóng nên nối vào được, nhưng hỏi sai mã số thì không nhận được gì.
    final stranger = FakeGuestRadio(air, 50);
    air.guests.add(stranger);
    await stranger.connect(stranger.host);
    final write = air.service!.characteristics.first;
    Future<void> ask(FakeGuestRadio g) => g.writeCharacteristic(g.host, write,
        value: PartCodec.split(Uint8List.fromList([2, 0, 0, ...List.filled(16, 0)]), 180).single, type: GATTCharacteristicWriteType.withResponse);
    final heard = stranger.notified.stream.first;
    await ask(stranger);
    expect((await heard).value.sublist(5), [1], reason: 'trả lời không có gì');
    final second = FakeGuestRadio(air, 51);
    air.guests.add(second);
    await second.connect(second.host);
    await expectLater(ask(second), throwsStateError);
    await Future<void>.delayed(quick * 2);
    expect(stranger.linked, isFalse);
    final near = BluetoothGuest(air.phone());
    addTearDown(near.close);
    await near.find(id);
    expect(await near.take('offer'), [1, 2, 3]);
    await Future<void>.delayed(quick * 2);
    expect(await near.take('offer'), [1, 2, 3], reason: 'khách biết mã số thì được ở lại');
  });

  test('Bluetooth tắt, bị từ chối, hay máy không có: đường mạng vẫn chạy, và nói đúng lý do', () async {
    final radio = air.phone();
    for (final (state, allow, status) in [
      (BluetoothLowEnergyState.poweredOff, true, BluetoothStatus.off),
      (BluetoothLowEnergyState.unauthorized, false, BluetoothStatus.denied),
      (BluetoothLowEnergyState.unsupported, true, BluetoothStatus.unsupported),
    ]) {
      air.host
        ..state = state
        ..allow = allow;
      final i = await Invitation.open('https://relay.example', radio: radio, lan: noLan);
      expect([i.bluetooth.status, i.overBluetooth, i.online], [status, false, true]);
      expect('${i.host.offer}', isNot(contains('b=1')));
      await i.close();
      await expectLater(Invitation.open('', radio: radio, lan: noLan),
          throwsA(isA<RemoteException>().having((e) => '$e', 'nhắc Bluetooth', status == BluetoothStatus.unsupported ? isNot(contains('Bluetooth')) : contains('Bluetooth'))));
    }
    air.host
      ..state = BluetoothLowEnergyState.unauthorized
      ..allow = true;
    final i = await Invitation.open('', radio: radio, lan: noLan);
    expect(i.overBluetooth, isTrue, reason: 'vừa cho phép là dùng được ngay');
    await i.close();
    // Môi trường kiểm thử không có plugin, giống hệt HarmonyOS.
    final none = BluetoothHost(Bluetooth(canHost: true));
    expect([await none.open('ab' * 16), none.status], [null, BluetoothStatus.unsupported]);
    final guest = BluetoothGuest(Bluetooth(canJoin: true));
    expect([await guest.find('ab' * 16), guest.status], [null, BluetoothStatus.unsupported]);
    // Linux vào được máy khác nhưng không tự mời được.
    final linux = BluetoothHost(air.phone(canHost: false));
    expect([await linux.open('ab' * 16), linux.status], [null, BluetoothStatus.unsupported]);
  });

  test('không thấy máy mời thì dừng đúng hạn; đóng trang thì dừng ngay', () async {
    final a = BluetoothGuest(air.phone(), searchLimit: quick);
    expect(await a.find('ab' * 16), isNull);
    expect(a.status, BluetoothStatus.ready);
    final b = BluetoothGuest(air.phone()), clock = Stopwatch()..start(), finding = b.find('ab' * 16);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    b.close();
    expect(await finding, isNull);
    expect(clock.elapsed, lessThan(const Duration(seconds: 2)));
    expect(air.guests.any((g) => g.scanning), isFalse);
  });

  test('danh sách máy đã ghép: thay mục cũ của cùng một máy, giữ máy trùng tên, qua được lần khoá', () async {
    final m = await Machine.create(const []), v = m.vault;
    addTearDown(m.close);
    PairedDevice d(String name, int day, {String? id, bool nfc = false}) =>
        PairedDevice(name, device: id, route: PairingRoute.bluetooth, quantumSafe: id != null, nfc: nfc, time: DateTime(2026, 12, day));
    await v.rememberPaired(d('Android', 1));
    await v.rememberPaired(d('Android', 2));
    await v.rememberPaired(d('Pixel', 3, id: 'aa' * 12));
    await v.rememberPaired(d('Pixel của An', 4, id: 'aa' * 12, nfc: true));
    expect([for (final x in v.paired) x.name], ['Pixel của An', 'Android', 'Android']);
    await v.setLock(password: 'mậtkhẩu1', deviceAuth: false);
    await v.lock();
    expect(v.paired, isEmpty);
    await v.unlockWithPassword('mậtkhẩu1');
    final first = v.paired.first;
    expect([first.nfc, first.quantumSafe, first.route, first.time], [true, true, PairingRoute.bluetooth, DateTime(2026, 12, 4)]);
    await v.forgetPaired(first);
    expect(v.paired.length, 2);
    await v.setLocal('paired', ['hỏng', {'n': 'x'}]);
    expect(v.paired, isEmpty);
    expect(await v.ownDeviceId(), await v.ownDeviceId());
  });
}
