import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:relay/relay.dart';

import '../platform/bluetooth.dart';
import '../platform/bridge.dart';
import '../platform/nfc.dart';
import 'activity.dart';
import 'settings.dart';
import 'sync.dart';
import 'vault.dart';

/// Máy chủ chuyển tiếp mặc định của bản dựng, truyền bằng `--dart-define-from-file=config/oauth.json`.
/// Để trống thì hai máy chỉ gặp nhau qua mạng nội bộ, trừ khi người dùng tự điền địa chỉ.
const defaultRelay = String.fromEnvironment('RELAY_URL');

/// Địa chỉ của máy này trong mạng nội bộ, đường có khả năng tới được nhất đứng trước.
Future<List<String>> lanAddresses() async {
  final List<NetworkInterface> all;
  try {
    all = await NetworkInterface.list(type: InternetAddressType.IPv4);
  } on Exception {
    return const [];
  }
  final list = [
    for (final n in all)
      for (final a in n.addresses)
        if (!a.isLoopback && isPrivateHost(a.address)) (_rank(n.name.toLowerCase()), a.address),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (_, a) in list) a];
}

/// Card mạng ảo của máy ảo, Docker, VPN xếp sau cùng.
int _rank(String name) => RegExp(r'docker|veth|virbr|vethernet|virtual|vmnet|vmware|^br-|^utun|^tun|^tap|wsl|hyper-v').hasMatch(name)
    ? 2
    : (RegExp(r'^(wl|en|eth)|wi-?fi|wireless').hasMatch(name) ? 0 : 1);

/// Tên máy này hiện trên máy kia: tên người dùng đặt, không có thì tên kiểu máy.
Future<String> deviceNameOf(Settings s) async => s.deviceName ?? await Nfc.model() ?? deviceName();

String deviceName() => isOhos
    ? 'HarmonyOS'
    : Platform.isAndroid
        ? 'Android'
        : Platform.isIOS
            ? 'iPhone, iPad'
            : Platform.localHostname;

/// Lời mời đang mở của máy này, kèm máy chủ tạm trong mạng nội bộ.
class Invitation {
  Invitation._(this.host, this._server, this.bluetooth, {required this.nearby, required this.online});
  final PairingHost host;
  final RelayServer? _server;

  /// Đường Bluetooth, kèm lý do nếu không dùng được.
  final BluetoothHost bluetooth;
  bool _closed = false;

  /// Tới được qua mạng nội bộ, qua Internet.
  final bool nearby, online;

  /// Tới được qua Bluetooth, kể cả khi hai máy không có mạng nào.
  bool get overBluetooth => host.offer.bluetooth;

  static const lifetime = Duration(minutes: 5);

  static Future<Invitation> open(String relay, {String? name, Bluetooth? radio, Future<List<String>> Function() lan = lanAddresses}) async {
    final addresses = await lan();
    RelayServer? server;
    for (var port = PairingCode.firstPort; addresses.isNotEmpty && server == null && port < PairingCode.firstPort + 10; port++) {
      final s = RelayServer(memoryLimit: 24 << 20);
      try {
        await s.start(InternetAddress.anyIPv4, port);
        server = s;
      } on SocketException {
        // Cổng đang bận, thử cổng kế tiếp.
      }
    }
    final near = [if (server != null) for (final a in addresses.take(4)) 'http://$a:${server.port}'];
    final bluetooth = BluetoothHost(radio ?? Bluetooth.shared);
    final host = await PairingHost.create(
        urls: [...near, if (relay.isNotEmpty) relay],
        listen: [if (server != null) 'http://127.0.0.1:${server.port}', if (relay.isNotEmpty) relay],
        name: name ?? deviceName(),
        bluetooth: bluetooth.open);
    if (near.isEmpty && relay.isEmpty && !host.offer.bluetooth) {
      host.close();
      throw RemoteException(bluetooth.status == BluetoothStatus.unsupported
          ? tr('Máy này chưa nối mạng. Hãy bật Wi-Fi rồi thử lại.', 'This device is not on a network. Turn on Wi-Fi and try again.')
          : tr('Máy này chưa nối mạng. Hãy bật Wi-Fi, hoặc bật và cho phép Bluetooth, rồi thử lại.',
              'This device is not on a network. Turn on Wi-Fi, or turn on and allow Bluetooth, then try again.'));
    }
    return Invitation._(host, server, bluetooth, nearby: near.isNotEmpty, online: relay.isNotEmpty);
  }

  /// Chờ máy khách đọc xong gói cuối rồi mới được đóng.
  Future<void> delivered(PairingGuest guest) => guest.route == PairingRoute.bluetooth
      ? bluetooth.delivered.timeout(const Duration(minutes: 5), onTimeout: () {})
      : Future<void>.delayed(const Duration(seconds: 3));

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    host.close();
    bluetooth.close();
    await _server?.close();
  }
}

/// Cách giữ hai máy đồng bộ sau khi ghép.
enum KeepInSync { existing, relay, hub, unavailable }

/// [lan] là máy này có địa chỉ trong mạng nội bộ. Trạm đồng bộ trên máy tính cần có, còn ghép qua Bluetooth thì không.
KeepInSync keepInSyncMode(SyncService sync, String relay, {bool lan = true}) => switch (sync.provider) {
      'hub' when !lan => KeepInSync.unavailable,
      'webdav' || 's3' || 'relay' || 'hub' => KeepInSync.existing,
      null when relay.isNotEmpty => KeepInSync.relay,
      null when isDesktop && lan => KeepInSync.hub,
      _ => KeepInSync.unavailable,
    };

/// Cấu hình đồng bộ để trao cho máy kia.
Future<Map<String, Object?>> shareableConfig(SyncService sync) async {
  final c = sync.config!;
  if (c['provider'] != 'hub') return c;
  final address = (await lanAddresses()).firstOrNull ??
      (throw RemoteException(tr('Máy này chưa nối mạng. Hãy bật Wi-Fi rồi thử lại.', 'This device is not on a network. Turn on Wi-Fi and try again.')));
  return {...c, 'provider': 'relay', 'url': 'http://$address:${SyncService.hubPort}'};
}

/// Chỉ nhận loại kho và địa chỉ an toàn: máy kia không được sai máy này ghi vào thư mục tuỳ ý hay gửi
/// mật khẩu qua HTTP ra Internet.
bool acceptableConfig(Map<String, Object?> c) {
  final url = Uri.tryParse(switch (c['provider']) {
    'relay' || 'webdav' => c['url'] as String? ?? '',
    's3' => c['endpoint'] as String? ?? '',
    _ => '',
  });
  return url != null && url.host.isNotEmpty && (url.scheme == 'https' || (url.scheme == 'http' && isPrivateHost(url.host)));
}

/// Gộp dữ liệu máy kia gửi sang. Trả về số tài khoản mới.
///
/// Hai máy từng thêm riêng cùng một khoá thì chỉ giữ một bản. Cả hai máy phải chọn cùng một bản, nếu không thì mỗi máy
/// bỏ bản của mình và tài khoản mất ở cả hai: luôn giữ bản của máy mời. [host] là máy này đang mời.
Future<int> receiveAccounts(Vault v, PairingPayload p, String from, {bool host = false}) async {
  final before = {for (final a in v.accounts) a.id};
  if (p.oneWay) {
    await v.restore([for (final a in p.accounts) if (before.contains(a.id) || !v.isDuplicate(a)) a]);
  } else {
    final now = DateTime.now().millisecondsSinceEpoch, mine = v.accounts;
    List<Account> twins(List<Account> of, List<Account> other) {
      final ids = {for (final a in other) a.id};
      return [for (final a in of) if (a.isActive && a.isTimeBased && !ids.contains(a.id) && other.any((b) => b.isActive && a.sameSecretAs(b))) a];
    }

    if (host) {
      final drop = {for (final a in twins(p.accounts, mine)) a.id};
      await v.applySync([for (final a in p.accounts) drop.contains(a.id) ? a.copyWith(deletedAt: () => now).edited() : a], content: true);
    } else {
      final drop = twins(mine, p.accounts);
      if (drop.isNotEmpty) await v.moveToTrash(drop);
      await v.applySync(p.accounts, content: true);
    }
  }
  final added = v.accounts.where((a) => !before.contains(a.id)).length;
  await v.record(Event.paired, from);
  return added;
}
