import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;

import 'account.dart';
import 'base32.dart';
import 'envelope.dart';
import 'mailbox.dart';
import 'messages.dart';
import 'mlkem.dart';
import 'remote/remote_store.dart';

/// Ghép hai máy bằng một mã QR, hoặc bằng [PairingCode] gõ tay khi máy kia không có camera.
///
/// Mã QR mang khoá công khai dùng một lần của máy mời và một khoá bí mật chung, nên chỉ máy quét được
/// mã mới nói chuyện được, và không ai đứng giữa thay khoá được. Hai máy cùng tính ra một mã số ngắn;
/// người dùng so mã rồi mới bấm đồng ý, phòng khi có người khác chụp trộm mã QR.
///
///     chủ -> khách   offer: chính nội dung mã QR cho máy gõ mã tay, và khoá công khai ML-KEM
///     khách -> chủ   hello: khoá công khai, bản mã ML-KEM, tên máy
///     chủ -> khách   reply: dữ liệu, hoặc từ chối
///     khách -> chủ   data:  dữ liệu của khách
///
/// Khoá phiên trộn X25519 với ML-KEM-768: ai ghi lại gói tin hôm nay để chờ máy tính lượng tử cũng không mở được,
/// và một trong hai cách hỏng thì cách kia vẫn giữ. Khoá ML-KEM dài 1184 byte, nhét vào mã QR thì khó quét, nên mã QR
/// chỉ mang dấu SHA-256 của nó. Gặp bản ứng dụng trước 1.6.0 thì tự lùi về X25519; người đứng giữa không ép lùi
/// được, vì khi đó hai máy ra hai khoá khác nhau.
class PairingOffer {
  PairingOffer(
      {required this.id, required this.psk, required this.publicKey, required this.urls, required this.name, this.kemMark, this.kemKey, this.bluetooth = false});
  final String id, name;
  final Uint8List psk, publicKey;

  /// Dấu SHA-256 của khoá công khai ML-KEM. Null khi máy mời là bản cũ.
  final Uint8List? kemMark;

  /// Khoá ML-KEM, khi đã lấy được từ hộp thư.
  final Uint8List? kemKey;

  /// Các đường tới máy mời: địa chỉ trong mạng Wi-Fi trước, máy chủ trên Internet sau.
  final List<String> urls;

  /// Tới được qua Bluetooth.
  final bool bluetooth;

  static const _scheme = 'htc2fa';
  static bool looksLike(String text) => text.trim().toLowerCase().startsWith('$_scheme://pair?');

  @override
  String toString() {
    final q = [
      'v=1',
      'i=$id',
      'k=${base64Url.encode(psk).replaceAll('=', '')}',
      'p=${base64Url.encode(publicKey).replaceAll('=', '')}',
      if (kemMark != null) 'm=${base64Url.encode(kemMark!).replaceAll('=', '')}',
      if (bluetooth) 'b=1',
      for (final u in urls) 'u=${Uri.encodeQueryComponent(u)}',
      'n=${Uri.encodeQueryComponent(name)}',
    ];
    return '$_scheme://pair?${q.join('&')}';
  }

  factory PairingOffer.parse(String text) {
    try {
      final q = Uri.parse(text.trim()).queryParametersAll;
      if (q['v']!.single != '1') {
        throw FormatException(tr('Mã được tạo bởi phiên bản mới hơn, hãy cập nhật ứng dụng', 'The code was made by a newer version, please update the app'));
      }
      final id = q['i']!.single;
      Uint8List bytes(String k) => base64Url.decode(base64Url.normalize(q[k]!.single));
      final psk = bytes('k'), publicKey = bytes('p'), mark = q.containsKey('m') ? bytes('m') : null;
      final urls = q['u'] ?? const <String>[], bluetooth = q['b']?.single == '1';
      if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(id) || psk.length != 32 || publicKey.length != 32 || (mark != null && mark.length != 32) || (urls.isEmpty && !bluetooth) || urls.length > 8 || !urls.every(_allowed)) {
        throw const FormatException();
      }
      return PairingOffer(
          id: id, psk: psk, publicKey: publicKey, urls: urls, name: _short(q['n']?.single ?? ''), kemMark: mark, bluetooth: bluetooth);
    } on FormatException catch (e) {
      if (e.message.isNotEmpty) rethrow;
    } on Object {
      // Thiếu trường hoặc sai kiểu.
    }
    throw FormatException(tr('Mã ghép nối không hợp lệ', 'The pairing code is not valid'));
  }

  /// Gắn khoá ML-KEM đọc từ hộp thư. Khoá không khớp dấu trong mã QR thì từ chối.
  Future<PairingOffer> _withKem(Map<Object?, Object?> box) async {
    if (kemMark == null) return this;
    final text = box['kem'], key = text is String ? base64.decode(text) : null;
    if (key == null || !_same((await Sha256().hash(key)).bytes, kemMark!)) {
      throw FormatException(tr('Mã ghép nối không hợp lệ', 'The pairing code is not valid'));
    }
    return PairingOffer(
        id: id, psk: psk, publicKey: publicKey, urls: urls, name: name, kemMark: kemMark, kemKey: key, bluetooth: bluetooth);
  }

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  static bool _allowed(String url) {
    final u = Uri.tryParse(url);
    return u != null && u.host.isNotEmpty && (u.scheme == 'https' || (u.scheme == 'http' && isPrivateHost(u.host)));
  }
}

/// Mã gõ tay: 10 ký tự bí mật (50 bit) và 4 ký tự chỉ địa chỉ máy mời trong mạng nội bộ.
///
/// 50 bit là ít, nên mã phải qua Argon2id mới thành khoá, chỉ dùng một lần và chết sau vài phút: không
/// đủ thời gian để dò.
class PairingCode {
  PairingCode._(this._secret, this._address);
  final String _secret;
  final int _address;

  /// Bảng Crockford: không có I, L, O, U nên không lẫn với 1 và 0.
  static const _chars = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  static const firstPort = 47262, _noLan = 15;

  /// [lan] là địa chỉ `http://192.168.1.5:47262` của máy mời, null nếu chỉ gặp nhau qua Internet.
  factory PairingCode.create(String? lan) {
    var address = _noLan;
    if (lan != null) {
      final u = Uri.parse(lan), port = u.port - firstPort;
      final [_, _, c, d] = u.host.split('.').map(int.parse).toList();
      if (port >= 0 && port < _noLan) address = c << 12 | d << 4 | port;
    }
    return PairingCode._([for (final b in randomBytes(10)) _chars[b & 31]].join(), address);
  }

  factory PairingCode.parse(String text) {
    final s = text.toUpperCase().replaceAll(RegExp(r'[\s\-–—]'), '').replaceAll('O', '0').replaceAll(RegExp('[IL]'), '1');
    if (s.length != 14 || s.split('').any((c) => !_chars.contains(c))) {
      throw FormatException(tr('Mã kết nối gồm 14 chữ và số, hãy kiểm tra lại', 'The connection code has 14 letters and digits, please check it'));
    }
    return PairingCode._(s.substring(0, 10), s.substring(10).split('').fold(0, (n, c) => n << 5 | _chars.indexOf(c)));
  }

  /// `ABCDE-FGHJK-MNPQ`.
  @override
  String toString() {
    final a = [for (var i = 15; i >= 0; i -= 5) _chars[_address >> i & 31]].join();
    return '${_secret.substring(0, 5)}-${_secret.substring(5)}-$a';
  }

  /// Địa chỉ của máy mời, ghép với phần đầu của địa chỉ [mine] trên máy này.
  List<String> urls(List<String> mine) {
    final port = _address & 15;
    if (port == _noLan) return const [];
    return {
      for (final ip in mine) 'http://${ip.split('.').take(2).join('.')}.${_address >> 12}.${_address >> 4 & 255}:${firstPort + port}',
    }.toList();
  }

  /// Mã hộp thư và khoá chung.
  Future<(String, Uint8List)> derive() async {
    final out = await argon2id(utf8.encode(_secret), utf8.encode('htc2fa-pair-code-1'),
        memory: 65536, iterations: 2, lanes: 1, length: 48);
    return (hexEncode(out.sublist(0, 16)), out.sublist(16));
  }
}

String _short(String name) => name.length > 40 ? name.substring(0, 40) : name;

/// Máy kia tự khai, nên chỉ nhận đúng dạng.
String? _deviceId(Object? id) => id is String && RegExp(r'^[0-9a-f]{16,32}$').hasMatch(id) ? id : null;

/// Thứ hai máy trao cho nhau.
class PairingPayload {
  PairingPayload(this.accounts, {this.sync, this.password, this.oneWay = false, this.device});
  final List<Account> accounts;

  /// Mã số ngẫu nhiên của máy gửi, để lần sau nhận ra vẫn là máy đó. Null khi máy kia là bản cũ.
  final String? device;

  /// Chỉ gửi vài tài khoản sang, không cần máy kia gửi lại gì.
  final bool oneWay;

  /// Cấu hình đồng bộ và mật khẩu sao lưu, để máy mới dùng chung kho đồng bộ.
  final Map<String, Object?>? sync;
  final String? password;

  Map<String, Object?> _toJson() =>
      {'accounts': [for (final a in accounts) a.toJson()], 'sync': ?sync, 'password': ?password, 'device': ?device, if (oneWay) 'oneWay': true};

  factory PairingPayload._fromJson(Map<Object?, Object?> j) => PairingPayload(
        [for (final a in j['accounts'] as List) Account.fromJson((a as Map).cast())],
        sync: (j['sync'] as Map?)?.cast(),
        password: j['password'] as String?,
        oneWay: j['oneWay'] == true,
        device: _deviceId(j['device']),
      );
}

class PairingRefused implements Exception {
  @override
  String toString() => tr('Máy kia đã từ chối kết nối', 'The other device refused the connection');
}

final _x25519 = X25519();

class _Keys {
  _Keys(this.guest, this.host, this.code, this.quantumSafe);
  final Uint8List guest, host;

  /// Sáu chữ số để người dùng so hai màn hình.
  final String code;

  /// Khoá phiên có phần ML-KEM.
  final bool quantumSafe;

  static Future<_Keys> derive(PairingOffer o, SimpleKeyPair mine, Uint8List theirs, Uint8List guestPublic, {Uint8List? kemShared, Uint8List? kemCipher}) async {
    final shared = await _x25519.sharedSecretKey(
        keyPair: mine, remotePublicKey: SimplePublicKey(theirs, type: KeyPairType.x25519));
    final hybrid = kemShared != null;
    final out = await (await Hkdf(hmac: Hmac.sha256(), outputLength: 72).deriveKey(
            secretKey: hybrid ? SecretKey([...await shared.extractBytes(), ...kemShared]) : shared,
            nonce: o.psk,
            info: [
          ...utf8.encode('htc2fa-pair-${hybrid ? 2 : 1}|${o.id}|'),
          ...o.publicKey,
          ...guestPublic,
          if (hybrid) ...[...o.kemMark!, ...(await Sha256().hash(kemCipher!)).bytes],
        ]))
        .extractBytes();
    final b = Uint8List.fromList(out);
    final n = ByteData.sublistView(b, 64).getUint32(0);
    return _Keys(b.sublist(0, 32), b.sublist(32, 64), (n % 1000000).toString().padLeft(6, '0'), hybrid);
  }
}

/// Chờ một gói tới hết [limit]. Mạng chập một nhịp (điện thoại đổi Wi-Fi) thì nghỉ [pause] rồi hỏi lại, chỉ bỏ cuộc khi
/// hỏng năm lần liền.
Future<Uint8List> waitFor(Mailbox mail, String slot, Duration limit, {Duration pause = const Duration(seconds: 2)}) async {
  final clock = Stopwatch()..start();
  var failures = 0;
  while (clock.elapsed < limit) {
    try {
      final b = await mail.take(slot);
      if (b != null) return b;
      failures = 0;
    } on RemoteException catch (e) {
      if (e.status != null || ++failures >= 5) rethrow;
      await Future<void>.delayed(pause);
    }
  }
  throw PairingExpired();
}

Future<Uint8List> _seal(Uint8List key, String slot, Map<String, Object?> json) =>
    seal(key, utf8.encode(jsonEncode(json)), aad: utf8.encode(slot));

Future<Map<Object?, Object?>> _open(Uint8List key, String slot, Uint8List sealed) async =>
    jsonDecode(utf8.decode(await unseal(key, sealed, aad: utf8.encode(slot)))) as Map;

/// Máy mời: hiện mã QR và chờ.
class PairingHost {
  PairingHost._(this.offer, this.code, this._listen, this._pair, this._kemSecret, this._client);
  final PairingOffer offer;

  /// Mã gõ tay, dẫn tới cùng một lời mời.
  final PairingCode code;
  final List<Mailbox> _listen;
  final SimpleKeyPair _pair;
  final Uint8List _kemSecret;
  final http.Client _client;
  bool _closed = false;

  /// [urls] là các đường máy khách đi tới, [listen] là các đường chính máy này dùng để nghe. [bluetooth] mở hộp thư
  /// qua Bluetooth cho lời mời mang mã số này, null nếu máy không có.
  static Future<PairingHost> create(
      {required List<String> urls,
      List<String>? listen,
      required String name,
      http.Client? client,
      Future<Mailbox?> Function(String id)? bluetooth}) async {
    final code = PairingCode.create(urls.where((u) => u.startsWith('http://')).firstOrNull);
    final (id, psk) = await code.derive();
    final pair = await _x25519.newKeyPair();
    final public = Uint8List.fromList((await pair.extractPublicKey()).bytes);
    final (kemKey, kemSecret) = MlKem768.newKeyPair();
    final near = await bluetooth?.call(id), web = client ?? http.Client();
    final offer = PairingOffer(
        id: id,
        psk: psk,
        publicKey: public,
        urls: urls,
        name: _short(name),
        kemMark: Uint8List.fromList((await Sha256().hash(kemKey)).bytes),
        kemKey: kemKey,
        bluetooth: near != null);
    return PairingHost._(offer, code, [?near, for (final u in listen ?? urls) HttpMailbox(u, id, web)], pair, kemSecret, web);
  }

  Future<PairingGuest> _greet(Mailbox mail, Uint8List hello) async {
    final public = hello.sublist(0, 32);
    // Bản cũ không gửi bản mã ML-KEM. Phần tên máy niêm phong không bao giờ dài tới cỡ đó.
    const cipherEnd = 32 + MlKem768.cipherLength;
    final hybrid = hello.length > cipherEnd, cipher = hybrid ? hello.sublist(32, cipherEnd) : null;
    final keys = await _Keys.derive(offer, _pair, public, public,
        kemShared: cipher == null ? null : MlKem768.decapsulate(_kemSecret, cipher), kemCipher: cipher);
    final about = await _open(keys.guest, 'hello', hello.sublist(hybrid ? cipherEnd : 32));
    return PairingGuest._(mail, keys, _short(about['name'] as String), _deviceId(about['device']));
  }

  /// Chờ máy khách trên mọi đường cùng lúc. Null nếu hết [limit] hoặc đã [close].
  Future<PairingGuest?> waitForGuest(Duration limit) {
    final found = Completer<PairingGuest?>(), clock = Stopwatch()..start();
    Future<void> listen(Mailbox mail) async {
      var published = false;
      while (!found.isCompleted && !_closed && clock.elapsed < limit) {
        try {
          if (!published) {
            await mail.put('offer', await _seal(offer.psk, 'offer', {'offer': '$offer', 'kem': base64.encode(offer.kemKey!)}));
            published = true;
          }
          final hello = await mail.take('hello');
          if (hello == null) continue;
          final guest = await _greet(mail, hello);
          if (!found.isCompleted) found.complete(guest);
        } on Object {
          // Đường này không thông hoặc lời chào giả: nghỉ một chút rồi thử lại.
          if (!_closed) await Future<void>.delayed(const Duration(seconds: 2));
        }
      }
    }

    unawaited(Future.wait([for (final u in _listen) listen(u)]).then((_) {
      if (!found.isCompleted) found.complete(null);
    }));
    return found.future;
  }

  void close() {
    _closed = true;
    for (final m in _listen) {
      m.close();
    }
    _client.close();
  }
}

/// Máy khách, nhìn từ phía máy mời.
class PairingGuest {
  PairingGuest._(this._mail, this._keys, this.name, this.device);
  final Mailbox _mail;
  final _Keys _keys;
  final String name;

  /// Xem [PairingPayload.device].
  final String? device;
  PairingRoute get route => _mail.route;
  String get code => _keys.code;
  bool get quantumSafe => _keys.quantumSafe;

  Future<void> refuse() async => _mail.put('reply', await _seal(_keys.host, 'reply', {'refused': true}));

  /// Gửi [mine] rồi nhận dữ liệu của máy khách.
  Future<PairingPayload> exchange(PairingPayload mine) async {
    await _mail.put('reply', await _seal(_keys.host, 'reply', mine._toJson()));
    if (mine.oneWay) return PairingPayload(const []);
    // Qua Bluetooth thì kho lớn đi lâu hơn. Máy kia bỏ đi giữa chừng thì hộp thư Bluetooth tự báo lỗi, không chờ hết giờ.
    final data = await waitFor(_mail, 'data', Duration(minutes: route == PairingRoute.bluetooth ? 10 : 3));
    return PairingPayload._fromJson(await _open(_keys.guest, 'data', data));
  }
}

/// Máy quét mã.
class PairingClient {
  PairingClient._(this._mail, this._keys);
  final Mailbox _mail;
  final _Keys _keys;
  String get code => _keys.code;
  bool get quantumSafe => _keys.quantumSafe;
  PairingRoute get route => _mail.route;

  /// [device] xem [PairingPayload.device]. [bluetooth] tìm máy đang phát lời mời có mã số cho trước, dùng khi không đường mạng nào thông.
  static Future<PairingClient> connect(PairingOffer offer,
      {required String name, String? device, http.Client? client, Future<Mailbox?> Function(String id)? bluetooth}) async {
    final c = client ?? http.Client();
    final url = offer.urls.isEmpty ? null : await _reachable(offer.urls, c);
    final mail = url != null ? HttpMailbox(url, offer.id, c) : (offer.bluetooth ? await bluetooth?.call(offer.id) : null);
    if (mail == null) throw _unreachable();
    if (offer.kemMark != null && offer.kemKey == null) {
      final sealed = await mail.take('offer') ?? (throw PairingExpired());
      final Map<Object?, Object?> box;
      try {
        box = await _open(offer.psk, 'offer', sealed);
      } on WrongPasswordException {
        throw FormatException(tr('Mã ghép nối không hợp lệ', 'The pairing code is not valid'));
      }
      offer = await offer._withKem(box);
    }
    final pair = await _x25519.newKeyPair();
    final public = Uint8List.fromList((await pair.extractPublicKey()).bytes);
    final (kemShared, kemCipher) = offer.kemKey == null ? (null, null) : MlKem768.encapsulate(offer.kemKey!);
    final keys = await _Keys.derive(offer, pair, offer.publicKey, public, kemShared: kemShared, kemCipher: kemCipher);
    await mail.put('hello', Uint8List.fromList([...public, ...?kemCipher, ...await _seal(keys.guest, 'hello', {'name': _short(name), 'device': ?device})]));
    return PairingClient._(mail, keys);
  }

  /// Tìm lời mời theo mã gõ tay. [mine] là các địa chỉ của máy này, [relay] là máy chủ trên Internet.
  static Future<PairingOffer> lookup(PairingCode code,
      {required List<String> mine, String? relay, http.Client? client, Future<Mailbox?> Function(String id)? bluetooth}) async {
    final c = client ?? http.Client();
    try {
      final (id, psk) = await code.derive();
      final found = Completer<PairingOffer?>();
      var reached = false;
      Future<PairingOffer> read(Uint8List sealed) async {
        final box = await _open(psk, 'offer', sealed);
        return PairingOffer.parse(box['offer'] as String)._withKem(box);
      }

      unawaited(Future.wait([
        for (final u in [...code.urls(mine), ?relay])
          () async {
            final sealed = await HttpMailbox(u, id, c).take('offer', wait: 0).timeout(const Duration(seconds: 8));
            reached = true;
            if (sealed == null) return;
            final offer = await read(sealed);
            if (!found.isCompleted) found.complete(offer);
          }()
              .catchError((Object _) {}),
      ]).then((_) {
        if (!found.isCompleted) found.complete(null);
      }));
      final offer = await found.future;
      if (offer != null) return offer;
      final near = await bluetooth?.call(id), sealed = await near?.take('offer');
      if (sealed != null) return await read(sealed);
      throw reached
          ? FormatException(tr('Không có máy nào đang chờ với mã này. Mã có thể đã hết hạn.', 'No device is waiting with this code. It may have expired.'))
          : _unreachable();
    } finally {
      if (client == null) c.close();
    }
  }

  static RemoteException _unreachable() => RemoteException(tr('Không tới được máy kia. Hãy cho hai máy dùng chung một mạng Wi-Fi, hoặc bật Bluetooth trên cả hai và để gần nhau.', 'Could not reach the other device. Put both devices on the same Wi-Fi network, or turn on Bluetooth on both and keep them close.'));

  /// Đường đầu tiên trả lời. Đường trong mạng nội bộ gần như luôn nhanh hơn Internet.
  static Future<String?> _reachable(List<String> urls, http.Client c) {
    final found = Completer<String?>();
    unawaited(Future.wait([
      for (final u in urls)
        c.get(Uri.parse('$u/v1/health')).timeout(const Duration(seconds: 6)).then((r) {
          if (r.statusCode == 200 && r.body == 'ok' && !found.isCompleted) found.complete(u);
        }).catchError((Object _) {}),
    ]).then((_) {
      if (!found.isCompleted) found.complete(null);
    }));
    return found.future;
  }

  /// Chờ người dùng đồng ý ở máy mời.
  Future<PairingPayload> receive() async {
    final j = await _open(_keys.host, 'reply', await waitFor(_mail, 'reply', const Duration(minutes: 4)));
    if (j['refused'] == true) throw PairingRefused();
    return PairingPayload._fromJson(j);
  }

  Future<void> send(PairingPayload mine) async => _mail.put('data', await _seal(_keys.guest, 'data', mine._toJson()));

  void close() => _mail.close();
}
