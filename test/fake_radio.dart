import 'dart:async';
import 'dart:typed_data';

import 'package:bluetooth_low_energy/bluetooth_low_energy.dart';
import 'package:hitechcloud_2fa/src/platform/bluetooth.dart';

class FakePeer implements Central, Peripheral {
  FakePeer(int n) : uuid = UUID.fromAddress(n);
  @override
  final UUID uuid;
}

class _Write implements GATTWriteRequest {
  _Write(this.value);
  @override
  final Uint8List value;
  @override
  int get offset => 0;
  final answered = Completer<bool>();
}

/// Một bộ phát và các máy quanh nó, thay cho sóng thật. Từng lệnh chờ một nhịp như máy thật.
class Air {
  Air({this.mtu = 185});
  int mtu;
  late final host = FakeHostRadio(this);
  UUID? advertised;
  GATTService? service;
  final guests = <FakeGuestRadio>[];

  /// Số mẩu còn chở được trước khi mất sóng. Null là không mất.
  int? cutAfter;
  int parts = 0, longest = 0;

  void carry(Uint8List part, FakeGuestRadio guest) {
    parts++;
    if (part.length > longest) longest = part.length;
    if (part.length > mtu - 3) throw StateError('mẩu ${part.length} byte dài quá MTU');
    if (cutAfter case final left?) cutAfter = left - 1;
    if (cutAfter == -1) {
      cutAfter = null;
      guest.drop();
      throw StateError('mất sóng');
    }
  }

  Bluetooth phone({bool canHost = true}) {
    final g = FakeGuestRadio(this, guests.length + 1);
    guests.add(g);
    return Bluetooth(central: () => g, peripheral: () => host, canHost: canHost, canJoin: true);
  }
}

class _Radio {
  var state = BluetoothLowEnergyState.poweredOn;
  bool allow = true;
  int asked = 0;
  final states = StreamController<BluetoothLowEnergyStateChangedEventArgs>.broadcast();
  Stream<BluetoothLowEnergyStateChangedEventArgs> get stateChanged => states.stream;

  void turn(BluetoothLowEnergyState s) {
    state = s;
    states.add(BluetoothLowEnergyStateChangedEventArgs(s));
  }

  Future<bool> authorize() async {
    asked++;
    if (allow) turn(BluetoothLowEnergyState.poweredOn);
    return allow;
  }
}

class FakeHostRadio extends _Radio implements PeripheralManager {
  FakeHostRadio(this._air);
  final Air _air;
  final connections = StreamController<CentralConnectionStateChangedEventArgs>.broadcast();
  final writes = StreamController<GATTCharacteristicWriteRequestedEventArgs>.broadcast();
  final notifies = StreamController<GATTCharacteristicNotifyStateChangedEventArgs>.broadcast();
  int disconnects = 0;

  @override
  Stream<CentralConnectionStateChangedEventArgs> get connectionStateChanged => connections.stream;
  @override
  Stream<GATTCharacteristicWriteRequestedEventArgs> get characteristicWriteRequested => writes.stream;
  @override
  Stream<GATTCharacteristicNotifyStateChangedEventArgs> get characteristicNotifyStateChanged => notifies.stream;
  @override
  Future<void> addService(GATTService service) async => _air.service = service;
  @override
  Future<void> removeService(GATTService service) async => _air.service = _air.service == service ? null : _air.service;
  @override
  Future<void> startAdvertising(Advertisement a) async => _air.advertised = a.serviceUUIDs.single;
  @override
  Future<void> stopAdvertising() async => _air.advertised = null;
  @override
  Future<int> getMaximumNotifyLength(Central central) async => _air.mtu - 3;
  @override
  Future<void> respondWriteRequest(GATTWriteRequest r) async => (r as _Write).answered.complete(true);
  @override
  Future<void> respondWriteRequestWithError(GATTWriteRequest r, {required GATTError error}) async => (r as _Write).answered.complete(false);

  FakeGuestRadio _guest(Central c) => _air.guests.firstWhere((g) => g.me == c);

  @override
  Future<void> disconnect(Central central) async {
    disconnects++;
    _guest(central).drop();
  }

  @override
  Future<void> notifyCharacteristic(Central central, GATTCharacteristic c, {required Uint8List value}) async {
    await Future<void>.delayed(Duration.zero);
    final g = _guest(central);
    if (!g.linked) throw StateError('đã ngắt');
    _air.carry(value, g);
    g.notified.add(GATTCharacteristicNotifiedEventArgs(g.host, c, value));
  }

  @override
  Object? noSuchMethod(Invocation i) => throw UnsupportedError('${i.memberName}');
}

class FakeGuestRadio extends _Radio implements CentralManager {
  FakeGuestRadio(this._air, int n) : me = FakePeer(n);
  final Air _air;
  final FakePeer me, host = FakePeer(99);
  bool linked = false;
  int scans = 0, failConnects = 0;
  Timer? _scan;
  final found = StreamController<DiscoveredEventArgs>.broadcast();
  final notified = StreamController<GATTCharacteristicNotifiedEventArgs>.broadcast();
  final connections = StreamController<PeripheralConnectionStateChangedEventArgs>.broadcast();

  void drop() {
    if (!linked) return;
    linked = false;
    connections.add(PeripheralConnectionStateChangedEventArgs(host, ConnectionState.disconnected));
    _air.host.connections.add(CentralConnectionStateChangedEventArgs(me, ConnectionState.disconnected));
  }

  bool get scanning => _scan != null;

  @override
  Stream<DiscoveredEventArgs> get discovered => found.stream;
  @override
  Stream<GATTCharacteristicNotifiedEventArgs> get characteristicNotified => notified.stream;
  @override
  Stream<PeripheralConnectionStateChangedEventArgs> get connectionStateChanged => connections.stream;

  @override
  Future<void> startDiscovery({List<UUID>? serviceUUIDs}) async {
    scans++;
    _scan = Timer.periodic(const Duration(milliseconds: 5), (_) {
      // Quanh đây còn có thiết bị khác, và máy thật đôi khi báo cả thứ không khớp bộ lọc.
      found.add(DiscoveredEventArgs(FakePeer(7), -40, Advertisement(serviceUUIDs: [UUID.short(0x180F)])));
      if (_air.advertised case final uuid?) found.add(DiscoveredEventArgs(host, -50, Advertisement(serviceUUIDs: [uuid])));
    });
  }

  @override
  Future<void> stopDiscovery() async {
    _scan?.cancel();
    _scan = null;
  }

  @override
  Future<void> connect(Peripheral p) async {
    if (p != host) throw StateError('nối nhầm máy');
    if (failConnects > 0) {
      failConnects--;
      throw StateError('nối hỏng');
    }
    linked = true;
  }

  @override
  Future<void> disconnect(Peripheral p) async => drop();
  @override
  Future<List<GATTService>> discoverGATT(Peripheral p) async => [_air.service!];
  @override
  Future<int> getMaximumWriteLength(Peripheral p, {required GATTCharacteristicWriteType type}) async => _air.mtu - 3;
  @override
  Future<void> setCharacteristicNotifyState(Peripheral p, GATTCharacteristic c, {required bool state}) async =>
      _air.host.notifies.add(GATTCharacteristicNotifyStateChangedEventArgs(me, c, state));

  @override
  Future<void> writeCharacteristic(Peripheral p, GATTCharacteristic c, {required Uint8List value, required GATTCharacteristicWriteType type}) async {
    if (!linked) throw StateError('đã ngắt');
    _air.carry(value, this);
    final r = _Write(value);
    _air.host.writes.add(GATTCharacteristicWriteRequestedEventArgs(me, c, r));
    if (!await r.answered.future) throw StateError('máy mời đang bận');
  }

  @override
  Object? noSuchMethod(Invocation i) => throw UnsupportedError('${i.memberName}');
}
