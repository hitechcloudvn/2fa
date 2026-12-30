import 'dart:async';
import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:bluetooth_low_energy/bluetooth_low_energy.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

import 'bridge.dart';

/// Bluetooth của máy này, để giao diện nói đúng việc cần làm.
enum BluetoothStatus { ready, off, denied, unsupported }

/// Ghép máy qua Bluetooth năng lượng thấp, dùng khi hai máy không có mạng chung.
///
/// Máy mời là thiết bị ngoại vi, phát một mã dịch vụ riêng cho từng lời mời: nửa đầu cố định của ứng dụng, nửa sau là
/// dấu băm của mã số lời mời. Nhờ vậy máy khách tìm đúng máy mà người đứng gần không đọc được mã số. Mọi gói đi qua đây
/// đã mã hoá đầu cuối sẵn, nên không cần ghép đôi Bluetooth trong cài đặt của máy.
class Bluetooth {
  Bluetooth({CentralManager Function()? central, PeripheralManager Function()? peripheral, bool? canHost, bool? canJoin})
      : _central = central ?? CentralManager.new,
        _peripheral = peripheral ?? PeripheralManager.new,
        // Trên Linux, BlueZ chưa cho gói này làm thiết bị ngoại vi. HarmonyOS chưa có bản gốc nào.
        canHost = canHost ?? (Platform.isAndroid || Platform.isIOS || Platform.isMacOS || Platform.isWindows),
        canJoin = canJoin ?? !isOhos;

  /// Kiểm thử thay bằng sóng giả.
  static Bluetooth shared = Bluetooth();

  final CentralManager Function() _central;
  final PeripheralManager Function() _peripheral;

  /// Mời được, và vào được máy khác, qua Bluetooth trên hệ điều hành này.
  final bool canHost, canJoin;

  /// Lần tắt sóng trước phải xong thì mới bật lại, vì cả ứng dụng dùng chung một bộ phát.
  Future<void> _turn = Future.value();

  static final writeId = UUID.fromString('7c1a5e02-2fa0-4c48-8b54-9d0c6e1f7a31');
  static final notifyId = UUID.fromString('7c1a5e03-2fa0-4c48-8b54-9d0c6e1f7a31');

  /// Mã dịch vụ của lời mời [id].
  static Future<UUID> serviceOf(String id) async {
    final mark = await Sha256().hash('htc2fa-ble|$id'.codeUnits);
    return UUID([0x7c, 0x1a, 0x5e, 0x01, 0x2f, 0xa0, 0x4c, 0x48, ...mark.bytes.take(8)]);
  }

  /// Hỏi quyền nếu cần rồi chờ bộ thu phát sẵn sàng. Không bao giờ ném lỗi.
  static Future<BluetoothStatus> _ready(BluetoothLowEnergyManager m) async {
    Future<BluetoothLowEnergyState> settle(BluetoothLowEnergyState from, Duration limit) async {
      if (m.state != from) return m.state;
      return m.stateChanged.map((e) => e.state).firstWhere((s) => s != from).timeout(limit, onTimeout: () => m.state);
    }

    // Máy Apple tự hỏi quyền ngay lần đầu và chỉ báo trạng thái khi người dùng đã trả lời.
    var s = await settle(BluetoothLowEnergyState.unknown, Duration(seconds: Platform.isIOS || Platform.isMacOS ? 30 : 3));
    if (s == BluetoothLowEnergyState.unauthorized) {
      try {
        if (!await m.authorize().timeout(const Duration(minutes: 1))) return BluetoothStatus.denied;
      } on UnsupportedError {
        return BluetoothStatus.denied;
      }
      s = await settle(s, const Duration(seconds: 3));
    }
    return switch (s) {
      BluetoothLowEnergyState.poweredOn => BluetoothStatus.ready,
      BluetoothLowEnergyState.poweredOff => BluetoothStatus.off,
      BluetoothLowEnergyState.unauthorized => BluetoothStatus.denied,
      BluetoothLowEnergyState.unsupported || BluetoothLowEnergyState.unknown => BluetoothStatus.unsupported,
    };
  }

  /// Mở trang quyền của ứng dụng trong cài đặt máy. Chỉ có trên điện thoại.
  Future<void> openSettings() async {
    try {
      await _central().showAppSettings();
    } on Object catch (e) {
      debugPrint('bluetooth: $e');
    }
  }
}

/// Tiến độ của gói đang chuyển.
class Transfer {
  Transfer(this.done, this.total, this.elapsed);
  final int done, total;
  final Duration elapsed;

  double get ratio => total == 0 ? 0 : (done / total).clamp(0, 1).toDouble();

  /// Byte mỗi giây, 0 khi chưa đủ dữ liệu để tính.
  int get speed => elapsed.inMilliseconds < 500 ? 0 : done * 1000 ~/ elapsed.inMilliseconds;
}

/// Gom tiến độ của các gói đủ lớn để người dùng phải chờ.
class _Meter {
  final value = ValueNotifier<Transfer?>(null);
  final _clock = Stopwatch();
  int _last = 0;
  bool _sending = false;

  void call(int done, int total, {required bool sending}) {
    if (total < 4096) return;
    if (done < _last || sending != _sending || !_clock.isRunning) {
      _clock
        ..reset()
        ..start();
    }
    _last = done;
    _sending = sending;
    value.value = Transfer(done, total, _clock.elapsed);
  }
}

RemoteException _lost() =>
    RemoteException(tr('Mất kết nối Bluetooth. Hãy để hai máy gần nhau rồi thử lại.', 'The Bluetooth connection was lost. Keep the devices close and try again.'));

const _stepLimit = Duration(seconds: 15);

/// Hộp thư của máy mời: nằm trong bộ nhớ, máy khách tới lấy qua sóng. Chỉ phát từ [open] tới [close].
class BluetoothHost implements Mailbox {
  BluetoothHost(this._radio, {this.idleLimit = const Duration(seconds: 20), this.returnLimit = const Duration(seconds: 45)});
  final Bluetooth _radio;

  /// Máy lạ nối vào mà không nói đúng mã số thì mời ra sau [idleLimit]. Máy khách rớt sóng thì được quay lại trong [returnLimit].
  final Duration idleLimit, returnLimit;

  /// Null khi chưa mở.
  BluetoothStatus? status;
  final _meter = _Meter(), _box = MemoryMailbox(), _watching = <StreamSubscription<Object?>>[];
  final _delivered = Completer<void>();
  PeripheralManager? _manager;
  GATTService? _service;
  GATTCharacteristic? _notify;
  _HostLink? _link;
  Timer? _idle, _leaving;
  Uint8List? _reply;
  String _id = '';
  bool _greeted = false, _broken = false, _closed = false;

  ValueListenable<Transfer?> get progress => _meter.value;

  /// Xong khi máy khách đã lấy trọn gói trả lời.
  Future<void> get delivered => _delivered.future;

  @override
  PairingRoute get route => PairingRoute.bluetooth;

  /// Bắt đầu phát lời mời [id]. Null khi máy không có, chưa bật hoặc chưa cho dùng Bluetooth, xem [status].
  Future<Mailbox?> open(String id) async {
    if (!_radio.canHost) {
      status = BluetoothStatus.unsupported;
      return null;
    }
    try {
      await _radio._turn;
      final m = _radio._peripheral();
      status = await Bluetooth._ready(m);
      if (status != BluetoothStatus.ready || _closed) return null;
      _manager = m;
      _id = id;
      final uuid = await Bluetooth.serviceOf(id);
      final notify = _notify = GATTCharacteristic.mutable(
          uuid: Bluetooth.notifyId,
          properties: const [GATTCharacteristicProperty.notify],
          permissions: const [GATTCharacteristicPermission.read],
          descriptors: const []);
      final service = _service = GATTService(uuid: uuid, isPrimary: true, includedServices: const [], characteristics: [
        GATTCharacteristic.mutable(
            uuid: Bluetooth.writeId,
            properties: const [GATTCharacteristicProperty.write],
            permissions: const [GATTCharacteristicPermission.write],
            descriptors: const []),
        notify,
      ]);
      _watching.addAll([
        m.characteristicNotifyStateChanged.listen((e) => e.state ? _adopt(e.central) : _left(e.central)),
        // Trả lời từng gói theo đúng thứ tự tới.
        m.characteristicWriteRequested.asyncMap(_written).listen((_) {}),
        m.stateChanged.listen((e) {
          if (e.state != BluetoothLowEnergyState.poweredOn) _left(_link?.central);
        }),
      ]);
      try {
        _watching.add(m.connectionStateChanged.listen((e) {
          if (e.state == ConnectionState.disconnected) _left(e.central);
        }));
      } on UnsupportedError {
        // Chỉ Android báo, các hệ khác báo qua việc thôi nhận thông báo.
      }
      await m.addService(service).timeout(_stepLimit);
      // Windows phát mã dịch vụ ngay khi thêm dịch vụ. Phát thêm lần nữa thì ra một gói không nối vào được.
      if (!Platform.isWindows) await m.startAdvertising(Advertisement(serviceUUIDs: [uuid])).timeout(_stepLimit);
      return this;
    } on Object catch (e) {
      // Không có Bluetooth thì vẫn ghép qua mạng như thường.
      debugPrint('bluetooth: $e');
      status = BluetoothStatus.unsupported;
      _stop();
      return null;
    }
  }

  /// Chỉ tiếp một máy khách mỗi lúc. Trả về đường truyền của [c], null nếu đang bận với máy khác.
  _HostLink? _adopt(Central c) {
    final now = _link;
    if (now != null) return now.central == c ? now : null;
    if (_closed) return null;
    final link = _link = _HostLink(this, c);
    _idle?.cancel();
    _idle = Timer(idleLimit, () {
      if (!link.trusted) _drop(link);
    });
    serveMailbox(link, _GuestView(this, link), _id, onProgress: (done, total, {required sending}) {
      _meter(done, total, sending: sending);
      if (sending && done >= total && link.replying && !_delivered.isCompleted) _delivered.complete();
    });
    return link;
  }

  Future<void> _written(GATTCharacteristicWriteRequestedEventArgs e) async {
    final m = _manager, link = e.characteristic.uuid == Bluetooth.writeId ? _adopt(e.central) : null;
    if (m == null) return;
    try {
      if (link == null) {
        await m.respondWriteRequestWithError(e.request, error: GATTError.insufficientResources);
        return await _disconnect(e.central);
      }
      final value = e.request.value;
      // Mẩu đầu của một gói: hỏi lại cỡ mẩu, vì MTU có thể vừa được thương lượng xong.
      if (value.isNotEmpty && value[0] & 0x80 != 0) link.partSize = (await m.getMaximumNotifyLength(e.central)).clamp(20, 512);
      await m.respondWriteRequest(e.request);
      link.receive(value);
    } on Object catch (e) {
      debugPrint('bluetooth: $e');
      if (link != null) _drop(link);
    }
  }

  void _left(Central? c) {
    if (_link case final link? when link.central == c) _drop(link);
  }

  void _drop(_HostLink link) {
    if (_link != link) return;
    _link = null;
    _idle?.cancel();
    link.end();
    unawaited(_disconnect(link.central));
    if (!_greeted || !link.trusted) return;
    _leaving?.cancel();
    _leaving = Timer(returnLimit, () {
      _broken = true;
      _box.close();
    });
  }

  Future<void> _disconnect(Central c) async {
    try {
      await _manager?.disconnect(c);
    } on Object {
      // Chỉ Android cắt được từ phía này. Máy khách sẽ tự rời đi.
    }
  }

  @override
  Future<void> put(String slot, Uint8List bytes) => _box.put(slot, bytes);

  @override
  Future<Uint8List?> take(String slot, {int wait = 20}) async {
    if (_broken) throw _lost();
    try {
      final b = await _box.take(slot, wait: wait);
      if (b == null && _broken) throw _lost();
      return b;
    } on PairingExpired {
      throw _broken ? _lost() : PairingExpired();
    }
  }

  void _stop() {
    for (final s in _watching) {
      unawaited(s.cancel());
    }
    _watching.clear();
    final m = _manager, link = _link, service = _service;
    _manager = null;
    _link = null;
    link?.end();
    if (m == null) return;
    Future<void> quiet(Future<void> Function() f) async {
      try {
        await f().timeout(const Duration(seconds: 3));
      } on Object catch (e) {
        debugPrint('bluetooth: $e');
      }
    }

    _radio._turn = () async {
      if (!Platform.isWindows) await quiet(m.stopAdvertising);
      if (link != null) await quiet(() => m.disconnect(link.central));
      if (service != null) await quiet(() => m.removeService(service));
    }();
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    _idle?.cancel();
    _leaving?.cancel();
    _box.close();
    _stop();
  }
}

/// Hộp thư như máy khách thấy. Chạm được vào đây nghĩa là máy khách biết mã số lời mời.
class _GuestView implements Mailbox {
  _GuestView(this._host, this._link);
  final BluetoothHost _host;
  final _HostLink _link;

  void _trust() {
    _link.trusted = true;
    _host._leaving?.cancel();
  }

  @override
  PairingRoute get route => PairingRoute.bluetooth;

  @override
  Future<void> put(String slot, Uint8List bytes) async {
    _trust();
    await _host._box.put(slot, bytes);
    _host._greeted = true;
  }

  @override
  Future<Uint8List?> take(String slot, {int wait = 20}) async {
    _trust();
    if (slot != 'reply') return _host._box.take(slot, wait: wait);
    // Rớt sóng giữa chừng thì máy khách phải lấy lại được gói này, nên giữ tới khi đóng lời mời.
    final reply = _host._reply ??= await _host._box.take(slot, wait: wait);
    _link.replying = reply != null;
    return reply;
  }

  @override
  void close() {}
}

class _HostLink implements PartLink {
  _HostLink(this._host, this.central);
  final BluetoothHost _host;
  final Central central;
  final _parts = StreamController<Uint8List>();

  /// Đã nói đúng mã số. Đang gửi gói trả lời.
  bool trusted = false, replying = false;

  @override
  int partSize = 20;
  @override
  Stream<Uint8List> get parts => _parts.stream;

  void receive(Uint8List part) {
    if (!_parts.isClosed) _parts.add(part);
  }

  void end() => unawaited(_parts.close());

  @override
  Future<void> send(Uint8List part) async {
    final m = _host._manager;
    if (m == null || _parts.isClosed) throw _lost();
    await m.notifyCharacteristic(central, _host._notify!, value: part).timeout(_stepLimit);
  }

  @override
  void close() => _host._drop(this);
}

/// Hộp thư của máy khách: tìm máy mời trong tầm sóng rồi nối vào. Rớt sóng giữa chừng thì tự nối lại một lần.
class BluetoothGuest implements Mailbox {
  BluetoothGuest(this._radio, {this.searchLimit = const Duration(seconds: 15)});
  final Bluetooth _radio;
  final Duration searchLimit;

  /// Null khi chưa tìm.
  BluetoothStatus? status;
  final _meter = _Meter(), _cancelled = Completer<void>();
  LinkMailbox? _box;
  _GuestLink? _link;
  String _id = '';

  ValueListenable<Transfer?> get progress => _meter.value;
  bool get _closed => _cancelled.isCompleted;

  @override
  PairingRoute get route => PairingRoute.bluetooth;

  /// Tìm máy đang phát lời mời [id]. Null nếu không thấy, hoặc máy này không dùng được Bluetooth, xem [status].
  Future<Mailbox?> find(String id) async {
    // Gõ mã tay thì lần tìm lời mời và lần kết nối dùng chung một đường.
    if (_link != null && id == _id && !_link!.ended) return this;
    if (!_radio.canJoin) {
      status = BluetoothStatus.unsupported;
      return null;
    }
    _id = id;
    try {
      await _radio._turn;
      final m = _radio._central();
      status = await Bluetooth._ready(m);
      return status == BluetoothStatus.ready && await _connect(m) ? this : null;
    } on Object catch (e) {
      debugPrint('bluetooth: $e');
      status = BluetoothStatus.unsupported;
      return null;
    }
  }

  /// Sóng yếu hay làm lần nối đầu hỏng, nên thử vài lần tới hết [searchLimit].
  Future<bool> _connect(CentralManager m) async {
    final clock = Stopwatch()..start(), uuid = await Bluetooth.serviceOf(_id);
    for (var i = 0; i < 3 && !_closed; i++) {
      final left = searchLimit - clock.elapsed;
      if (left <= Duration.zero) break;
      _GuestLink? link;
      try {
        final found = m.discovered.firstWhere((e) => e.advertisement.serviceUUIDs.contains(uuid));
        // Hết giờ mà chưa ai trả lời thì không để lỗi rơi ra ngoài.
        found.ignore();
        final Peripheral host;
        await m.startDiscovery(serviceUUIDs: [uuid]).timeout(_stepLimit);
        try {
          final e = await Future.any<DiscoveredEventArgs?>([found, _cancelled.future.then((_) => null)]).timeout(left, onTimeout: () => null);
          if (e == null) return false;
          host = e.peripheral;
        } finally {
          await m.stopDiscovery().timeout(_stepLimit);
        }
        link = await _GuestLink.open(m, host, uuid);
        if (_closed) throw _lost();
        _link = link;
        _box = LinkMailbox(link, _id, onProgress: _meter.call);
        return true;
      } on Object catch (e) {
        debugPrint('bluetooth: $e');
        link?.close();
      }
    }
    return false;
  }

  /// Làm [f]. Rớt sóng thì nối lại rồi làm lần nữa.
  Future<T> _steady<T>(Future<T> Function(LinkMailbox box, bool again) f) async {
    try {
      return await f(_box!, false);
    } on RemoteException {
      _link?.close();
      if (_closed || !await _connect(_radio._central())) throw _lost();
      return f(_box!, true);
    }
  }

  @override
  Future<void> put(String slot, Uint8List bytes) => _steady((box, again) async {
        try {
          await box.put(slot, bytes);
        } on PairingExpired {
          // Lần trước tới nơi rồi, chỉ có lời đáp bị mất.
          if (!again) rethrow;
        }
      });

  @override
  Future<Uint8List?> take(String slot, {int wait = 20}) => _steady((box, _) => box.take(slot, wait: wait));

  @override
  void close() {
    if (_closed) return;
    _cancelled.complete();
    _link?.close();
  }
}

class _GuestLink implements PartLink {
  _GuestLink._(this._manager, this._host);
  final CentralManager _manager;
  final Peripheral _host;
  final _parts = StreamController<Uint8List>();
  final _watching = <StreamSubscription<Object?>>[];
  GATTCharacteristic? _write;
  bool ended = false;

  @override
  int partSize = 20;
  @override
  Stream<Uint8List> get parts => _parts.stream;

  static Future<_GuestLink> open(CentralManager m, Peripheral host, UUID uuid) async {
    final link = _GuestLink._(m, host);
    try {
      link._watching.add(m.connectionStateChanged.listen((e) {
        if (e.peripheral == host && e.state == ConnectionState.disconnected) link._end();
      }));
      await m.connect(host).timeout(_stepLimit);
      try {
        // Chỉ Android phải xin; các hệ khác tự lấy mức cao nhất.
        await m.requestMTU(host, mtu: 517).timeout(_stepLimit);
      } on Object {
        // Không được thì dùng mẩu nhỏ, chậm hơn nhưng vẫn chạy.
      }
      final service = (await m.discoverGATT(host).timeout(_stepLimit)).firstWhere((s) => s.uuid == uuid);
      GATTCharacteristic at(UUID id) => service.characteristics.firstWhere((c) => c.uuid == id);
      final notify = at(Bluetooth.notifyId);
      link._write = at(Bluetooth.writeId);
      link._watching.add(m.characteristicNotified.listen((e) {
        if (e.peripheral == host && e.characteristic.uuid == notify.uuid && !link._parts.isClosed) link._parts.add(e.value);
      }));
      await m.setCharacteristicNotifyState(host, notify, state: true).timeout(_stepLimit);
      try {
        // Hỏi cỡ của kiểu ghi không chờ đáp: đó là đúng một gói. Kiểu chờ đáp thì iOS trả về 512, là ghi nhiều nhịp.
        link.partSize = (await m.getMaximumWriteLength(host, type: GATTCharacteristicWriteType.withoutResponse).timeout(_stepLimit)).clamp(20, 512);
      } on Object {
        // Giữ mẩu 20 byte, mức mọi máy đều nhận.
      }
      if (link.ended) throw _lost();
      return link;
    } on Object {
      link.close();
      rethrow;
    }
  }

  /// Chờ máy mời nhận từng mẩu rồi mới gửi mẩu sau, nên không bao giờ tràn.
  @override
  Future<void> send(Uint8List part) async {
    if (ended) throw _lost();
    await _manager.writeCharacteristic(_host, _write!, value: part, type: GATTCharacteristicWriteType.withResponse).timeout(_stepLimit);
  }

  void _end() {
    if (ended) return;
    ended = true;
    for (final s in _watching) {
      unawaited(s.cancel());
    }
    unawaited(_parts.close());
  }

  @override
  void close() {
    if (ended) return;
    _end();
    unawaited(_manager.disconnect(_host).timeout(_stepLimit).catchError((Object e) => debugPrint('bluetooth: $e')));
  }
}
