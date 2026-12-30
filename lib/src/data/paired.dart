import 'package:authcore/authcore.dart';

import 'vault.dart';

/// Một máy đã từng ghép với máy này.
class PairedDevice {
  PairedDevice(this.name, {this.device, required this.route, required this.quantumSafe, this.nfc = false, this.sentOnly = false, DateTime? time})
      : time = time ?? DateTime.now();

  final String name;

  /// Mã số máy kia tự khai, null khi máy kia là bản cũ.
  final String? device;
  final DateTime time;
  final PairingRoute route;

  /// Bắt đầu bằng một lần chạm NFC. Phiên có trộn ML-KEM. Chỉ gửi vài tài khoản sang.
  final bool nfc, quantumSafe, sentOnly;

  Map<String, Object?> _toJson() => {
        'n': name,
        'i': ?device,
        't': time.millisecondsSinceEpoch,
        'r': route.name,
        if (nfc) 'nfc': true,
        if (quantumSafe) 'q': true,
        if (sentOnly) 'o': true,
      };

  static PairedDevice? _fromJson(Object? j) => switch (j) {
        {'n': final String n, 't': final int t, 'r': final String r} when PairingRoute.values.asNameMap()[r] != null => PairedDevice(n,
            device: j['i'] as String?,
            time: DateTime.fromMillisecondsSinceEpoch(t),
            route: PairingRoute.values.byName(r),
            nfc: j['nfc'] == true,
            quantumSafe: j['q'] == true,
            sentOnly: j['o'] == true),
        _ => null,
      };
}

/// Danh sách máy đã ghép, nằm trong kho mã hoá, chỉ ở máy này, không đồng bộ.
extension PairedDevices on Vault {
  static const _key = 'paired', _mine = 'deviceId', _max = 50;

  /// Mới nhất trước.
  List<PairedDevice> get paired => [for (final j in localValue(_key) as List? ?? const []) ?PairedDevice._fromJson(j)]..sort((a, b) => b.time.compareTo(a.time));

  Future<void> _savePaired(Iterable<PairedDevice> list) async {
    if (status != VaultStatus.unlocked) return;
    await setLocal(_key, list.isEmpty ? null : [for (final d in list.take(_max)) d._toJson()]);
  }

  /// Ghép lại cùng một máy thì thay mục cũ. Bản cũ không có mã số thì không đoán theo tên: hai máy khác nhau hay trùng tên.
  Future<void> rememberPaired(PairedDevice d) => _savePaired([d, for (final x in paired) if (d.device == null || x.device != d.device) x]);

  Future<void> forgetPaired(PairedDevice d) => _savePaired([for (final x in paired) if (x.time != d.time || x.name != d.name) x]);

  /// Mã số ngẫu nhiên của máy này, chỉ gửi cho máy đã ghép, bên trong phiên mã hoá.
  Future<String> ownDeviceId() async {
    if (localValue(_mine) case final String id) return id;
    final id = hexEncode(randomBytes(12));
    await setLocal(_mine, id);
    return id;
  }
}
