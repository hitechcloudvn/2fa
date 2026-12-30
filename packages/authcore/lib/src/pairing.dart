import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;

import 'account.dart';
import 'base32.dart';
import 'envelope.dart';
import 'messages.dart';
import 'remote/remote_store.dart';

/// Ghép hai máy bằng một mã QR, hoặc bằng [PairingCode] gõ tay khi máy kia không có camera.
///
/// Mã QR mang khoá công khai dùng một lần của máy mời và một khoá bí mật chung, nên chỉ máy quét được
/// mã mới nói chuyện được, và không ai đứng giữa thay khoá được. Hai máy cùng tính ra một mã số ngắn;
/// người dùng so mã rồi mới bấm đồng ý, phòng khi có người khác chụp trộm mã QR.
///
///     chủ -> khách   offer: chính nội dung mã QR, cho máy gõ mã tay
///     khách -> chủ   hello: khoá công khai, tên máy
///     chủ -> khách   reply: dữ liệu, hoặc từ chối
///     khách -> chủ   data:  dữ liệu của khách
class PairingOffer {
  PairingOffer({required this.id, required this.psk, required this.publicKey, required this.urls, required this.name});
  final String id, name;
  final Uint8List psk, publicKey;

  /// Các đường tới máy mời: địa chỉ trong mạng Wi-Fi trước, máy chủ trên Internet sau.
  final List<String> urls;

  static const _scheme = 'htc2fa';
  static bool looksLike(String text) => text.trim().toLowerCase().startsWith('$_scheme://pair?');

  @override
  String toString() {
    final q = [
      'v=1',
      'i=$id',
      'k=${base64Url.encode(psk).replaceAll('=', '')}',
      'p=${base64Url.encode(publicKey).replaceAll('=', '')}',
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
      final [psk, publicKey] = [for (final k in ['k', 'p']) base64Url.decode(base64Url.normalize(q[k]!.single))];
      final urls = q['u'] ?? const [];
      if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(id) || psk.length != 32 || publicKey.length != 32 || urls.isEmpty || urls.length > 8 || !urls.every(_allowed)) {
        throw const FormatException();
      }
      return PairingOffer(id: id, psk: psk, publicKey: publicKey, urls: urls, name: _short(q['n']?.single ?? ''));
    } on FormatException catch (e) {
      if (e.message.isNotEmpty) rethrow;
    } on Object {
      // Thiếu trường hoặc sai kiểu.
    }
    throw FormatException(tr('Mã ghép nối không hợp lệ', 'The pairing code is not valid'));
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

/// Thứ hai máy trao cho nhau.
class PairingPayload {
  PairingPayload(this.accounts, {this.sync, this.password, this.oneWay = false});
  final List<Account> accounts;

  /// Chỉ gửi vài tài khoản sang, không cần máy kia gửi lại gì.
  final bool oneWay;

  /// Cấu hình đồng bộ và mật khẩu sao lưu, để máy mới dùng chung kho đồng bộ.
  final Map<String, Object?>? sync;
  final String? password;

  Map<String, Object?> _toJson() =>
      {'accounts': [for (final a in accounts) a.toJson()], 'sync': ?sync, 'password': ?password, if (oneWay) 'oneWay': true};

  factory PairingPayload._fromJson(Map<Object?, Object?> j) => PairingPayload(
        [for (final a in j['accounts'] as List) Account.fromJson((a as Map).cast())],
        sync: (j['sync'] as Map?)?.cast(),
        password: j['password'] as String?,
        oneWay: j['oneWay'] == true,
      );
}

class PairingRefused implements Exception {
  @override
  String toString() => tr('Máy kia đã từ chối kết nối', 'The other device refused the connection');
}

class PairingExpired implements Exception {
  @override
  String toString() => tr('Mã ghép nối đã hết hạn, hãy tạo mã mới', 'The pairing code has expired, please create a new one');
}

final _x25519 = X25519();

class _Keys {
  _Keys(this.guest, this.host, this.code);
  final Uint8List guest, host;

  /// Sáu chữ số để người dùng so hai màn hình.
  final String code;

  static Future<_Keys> derive(PairingOffer o, SimpleKeyPair mine, Uint8List theirs, Uint8List guestPublic) async {
    final shared = await _x25519.sharedSecretKey(
        keyPair: mine, remotePublicKey: SimplePublicKey(theirs, type: KeyPairType.x25519));
    final out = await (await Hkdf(hmac: Hmac.sha256(), outputLength: 72).deriveKey(
            secretKey: shared,
            nonce: o.psk,
            info: [...utf8.encode('htc2fa-pair-1|${o.id}|'), ...o.publicKey, ...guestPublic]))
        .extractBytes();
    final b = Uint8List.fromList(out);
    final n = ByteData.sublistView(b, 64).getUint32(0);
    return _Keys(b.sublist(0, 32), b.sublist(32, 64), (n % 1000000).toString().padLeft(6, '0'));
  }
}

class _Mail {
  _Mail(this.url, this.id, this.client);
  final String url, id;
  final http.Client client;

  Uri _uri(String slot, [int wait = 0]) => Uri.parse('$url/v1/box/$id/$slot${wait == 0 ? '' : '?wait=$wait'}');

  Future<void> put(String slot, Uint8List bytes) async {
    try {
      await send(client, bodyRequest('PUT', _uri(slot), const {}, bytes));
    } on RemoteConflict {
      throw PairingExpired(); // Mã này đã có máy khác dùng.
    }
  }

  /// Null khi hết lượt chờ.
  Future<Uint8List?> take(String slot, {int wait = 20}) async {
    final r = await send(client, bodyRequest('GET', _uri(slot, wait), const {}));
    return r.statusCode == 204 ? null : r.bodyBytes;
  }

  Future<Uint8List> wait(String slot, Duration limit) async {
    final clock = Stopwatch()..start();
    while (clock.elapsed < limit) {
      final b = await take(slot);
      if (b != null) return b;
    }
    throw PairingExpired();
  }
}

Future<Uint8List> _seal(Uint8List key, String slot, Map<String, Object?> json) =>
    seal(key, utf8.encode(jsonEncode(json)), aad: utf8.encode(slot));

Future<Map<Object?, Object?>> _open(Uint8List key, String slot, Uint8List sealed) async =>
    jsonDecode(utf8.decode(await unseal(key, sealed, aad: utf8.encode(slot)))) as Map;

/// Máy mời: hiện mã QR và chờ.
class PairingHost {
  PairingHost._(this.offer, this.code, this._listen, this._pair, this._client);
  final PairingOffer offer;

  /// Mã gõ tay, dẫn tới cùng một lời mời.
  final PairingCode code;
  final List<String> _listen;
  final SimpleKeyPair _pair;
  final http.Client _client;
  bool _closed = false;

  /// [urls] là các đường máy khách đi tới, [listen] là các đường chính máy này dùng để nghe.
  static Future<PairingHost> create(
      {required List<String> urls, List<String>? listen, required String name, http.Client? client}) async {
    final code = PairingCode.create(urls.where((u) => u.startsWith('http://')).firstOrNull);
    final (id, psk) = await code.derive();
    final pair = await _x25519.newKeyPair();
    final public = Uint8List.fromList((await pair.extractPublicKey()).bytes);
    return PairingHost._(PairingOffer(id: id, psk: psk, publicKey: public, urls: urls, name: _short(name)), code,
        listen ?? urls, pair, client ?? http.Client());
  }

  /// Chờ máy khách trên mọi đường cùng lúc. Null nếu hết [limit] hoặc đã [close].
  Future<PairingGuest?> waitForGuest(Duration limit) {
    final found = Completer<PairingGuest?>(), clock = Stopwatch()..start();
    Future<void> listen(String url) async {
      final mail = _Mail(url, offer.id, _client);
      var published = false;
      while (!found.isCompleted && !_closed && clock.elapsed < limit) {
        try {
          if (!published) {
            await mail.put('offer', await _seal(offer.psk, 'offer', {'offer': '$offer'}));
            published = true;
          }
          final hello = await mail.take('hello');
          if (hello == null) continue;
          final public = hello.sublist(0, 32);
          final keys = await _Keys.derive(offer, _pair, public, public);
          final name = (await _open(keys.guest, 'hello', hello.sublist(32)))['name'] as String;
          if (!found.isCompleted) found.complete(PairingGuest._(mail, keys, _short(name)));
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
    _client.close();
  }
}

/// Máy khách, nhìn từ phía máy mời.
class PairingGuest {
  PairingGuest._(this._mail, this._keys, this.name);
  final _Mail _mail;
  final _Keys _keys;
  final String name;
  String get code => _keys.code;

  Future<void> refuse() async => _mail.put('reply', await _seal(_keys.host, 'reply', {'refused': true}));

  /// Gửi [mine] rồi nhận dữ liệu của máy khách.
  Future<PairingPayload> exchange(PairingPayload mine) async {
    await _mail.put('reply', await _seal(_keys.host, 'reply', mine._toJson()));
    if (mine.oneWay) return PairingPayload(const []);
    final data = await _mail.wait('data', const Duration(minutes: 3));
    return PairingPayload._fromJson(await _open(_keys.guest, 'data', data));
  }
}

/// Máy quét mã.
class PairingClient {
  PairingClient._(this._mail, this._keys);
  final _Mail _mail;
  final _Keys _keys;
  String get code => _keys.code;

  static Future<PairingClient> connect(PairingOffer offer, {required String name, http.Client? client}) async {
    final c = client ?? http.Client();
    final url = await _reachable(offer.urls, c);
    if (url == null) throw _unreachable();
    final pair = await _x25519.newKeyPair();
    final public = Uint8List.fromList((await pair.extractPublicKey()).bytes);
    final keys = await _Keys.derive(offer, pair, offer.publicKey, public);
    final mail = _Mail(url, offer.id, c);
    await mail.put('hello', Uint8List.fromList([...public, ...await _seal(keys.guest, 'hello', {'name': _short(name)})]));
    return PairingClient._(mail, keys);
  }

  /// Tìm lời mời theo mã gõ tay. [mine] là các địa chỉ của máy này, [relay] là máy chủ trên Internet.
  static Future<PairingOffer> lookup(PairingCode code, {required List<String> mine, String? relay, http.Client? client}) async {
    final c = client ?? http.Client();
    try {
      final (id, psk) = await code.derive();
      final found = Completer<PairingOffer?>();
      var reached = false;
      unawaited(Future.wait([
        for (final u in [...code.urls(mine), ?relay])
          () async {
            final sealed = await _Mail(u, id, c).take('offer', wait: 0).timeout(const Duration(seconds: 8));
            reached = true;
            if (sealed == null) return;
            final offer = PairingOffer.parse((await _open(psk, 'offer', sealed))['offer'] as String);
            if (!found.isCompleted) found.complete(offer);
          }()
              .catchError((Object _) {}),
      ]).then((_) {
        if (!found.isCompleted) found.complete(null);
      }));
      return await found.future ??
          (throw reached
              ? FormatException(tr('Không có máy nào đang chờ với mã này. Mã có thể đã hết hạn.', 'No device is waiting with this code. It may have expired.'))
              : _unreachable());
    } finally {
      if (client == null) c.close();
    }
  }

  static RemoteException _unreachable() => RemoteException(tr('Không tới được máy kia. Hãy cho hai máy dùng chung một mạng Wi-Fi.', 'Could not reach the other device. Put both devices on the same Wi-Fi network.'));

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
    final j = await _open(_keys.host, 'reply', await _mail.wait('reply', const Duration(minutes: 4)));
    if (j['refused'] == true) throw PairingRefused();
    return PairingPayload._fromJson(j);
  }

  Future<void> send(PairingPayload mine) async => _mail.put('data', await _seal(_keys.guest, 'data', mine._toJson()));

  void close() => _mail.client.close();
}
