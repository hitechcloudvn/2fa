import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'account.dart';
import 'directory.dart';
import 'envelope.dart';
import 'otp.dart';

/// Nói chuyện với tiện ích trình duyệt (`extension/`) qua địa chỉ 127.0.0.1.
///
/// Trang web và ứng dụng khác trên máy cũng gọi được địa chỉ này, nên mọi gói tin đều mã hoá bằng khoá
/// riêng của từng trình duyệt. Khoá do ứng dụng sinh ra, trao một lần bằng [LinkCode] người dùng tự chép
/// sang. Trình duyệt chỉ nhận tên tài khoản và từng mã đã chọn, không bao giờ nhận khoá bí mật.
///
///     /v1/pair   {n, d}    d mở bằng khoá suy từ mã kết nối và n
///     /v1/ask    {id, d}   d mở bằng khoá của trình duyệt id
class LinkedBrowser {
  LinkedBrowser({required this.id, required this.name, required this.key, required this.added, this.lastUsed = 0});
  final String id, name;
  final Uint8List key;
  final int added, lastUsed;

  LinkedBrowser usedAt(DateTime t) =>
      LinkedBrowser(id: id, name: name, key: key, added: added, lastUsed: t.millisecondsSinceEpoch);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'key': base64.encode(key), 'added': added, 'lastUsed': lastUsed};

  factory LinkedBrowser.fromJson(Map<String, Object?> j) => LinkedBrowser(
      id: j['id'] as String,
      name: j['name'] as String,
      key: base64.decode(j['key'] as String),
      added: j['added'] as int,
      lastUsed: j['lastUsed'] as int? ?? 0);
}

/// Mã kết nối 80 bit, đủ dài để không dò được cả khi gói tin bị chép lại. Dùng một lần, sống 5 phút.
class LinkCode {
  LinkCode() : text = [for (final b in randomBytes(16)) _chars[b & 31]].join();
  static const _chars = '0123456789ABCDEFGHJKMNPQRSTVWXYZ', lifetime = Duration(minutes: 5);
  final String text;
  final _age = Stopwatch()..start();
  int _failures = 0;
  Duration get left => lifetime - _age.elapsed;
  bool get alive => left > Duration.zero && _failures < 20;

  /// `ABCD-EFGH-JKMN-PQRS`.
  @override
  String toString() => [for (var i = 0; i < 16; i += 4) text.substring(i, i + 4)].join('-');
}

/// Phần ứng dụng cung cấp cho [BrowserLink].
abstract interface class BrowserLinkHost {
  bool get locked;
  List<LinkedBrowser> get browsers;
  Future<void> saveBrowser(LinkedBrowser b);

  /// Các tài khoản được phép hiện trong trình duyệt.
  List<Account> get accounts;

  /// Tài khoản người dùng từng chọn cho mỗi trang web.
  Map<String, List<String>> get sites;
  Future<void> rememberSite(String host, Account a);

  /// Bỏ một lựa chọn đã nhớ cho trang [host].
  Future<void> forgetChoice(String host, String account);

  /// Trình duyệt tự xin ngắt kết nối.
  Future<void> removeBrowser(String id);

  /// Hỏi người dùng trước khi đưa mã, nếu họ muốn vậy.
  Future<bool> approve(LinkedBrowser b, Account a, String host);
  DateTime now();

  /// Nhận ảnh chụp trang web có mã QR. Trả về false khi trong ảnh không có mã 2FA nào.
  Future<bool> addFromPage(LinkedBrowser b, Uint8List image);
}

class BrowserLink {
  BrowserLink(this.host);
  final BrowserLinkHost host;

  /// Mã đang chờ trình duyệt nhập. Null là không nhận trình duyệt mới.
  LinkCode? pending;
  final _seen = <String, int>{};

  static Future<Uint8List> pairKey(String code, List<int> nonce) async => Uint8List.fromList(
      await (await Hkdf(hmac: Hmac.sha256(), outputLength: 32)
              .deriveKey(secretKey: SecretKey(utf8.encode(code)), nonce: nonce, info: utf8.encode('htc2fa-browser-1')))
          .extractBytes());

  static Future<String> encode(Uint8List key, String kind, Map<String, Object?> json) async =>
      base64.encode(await seal(key, utf8.encode(jsonEncode(json)), aad: utf8.encode(kind)));

  static Future<Map<String, Object?>> decode(Uint8List key, String kind, String data) async =>
      (jsonDecode(utf8.decode(await unseal(key, base64.decode(data), aad: utf8.encode(kind)))) as Map).cast();

  /// Trả về mã trạng thái HTTP và nội dung.
  Future<(int, String)> handle(String path, String body) async {
    if (host.locked) return (423, '');
    try {
      final j = (jsonDecode(body) as Map).cast<String, Object?>();
      return switch (path) {
        '/v1/pair' => await _pair(j),
        '/v1/ask' => await _ask(j),
        _ => (404, ''),
      };
    } on WrongPasswordException {
      if (path == '/v1/pair') pending?._failures++;
      return (401, '');
    } on Object {
      return (400, ''); // Gói tin không đúng dạng. Không trả chi tiết cho người gọi lạ.
    }
  }

  Future<(int, String)> _pair(Map<String, Object?> j) async {
    final code = pending;
    if (code == null || !code.alive) return (410, '');
    final key = await pairKey(code.text, base64.decode(j['n'] as String));
    final hello = await decode(key, 'pair', j['d'] as String);
    if (!identical(code, pending)) return (410, ''); // Hai trình duyệt gửi cùng lúc: chỉ nhận một.
    pending = null;
    final name = hello['name'] as String, b = LinkedBrowser(
        id: newId(), name: name.length > 40 ? name.substring(0, 40) : name, key: randomBytes(32), added: host.now().millisecondsSinceEpoch);
    await host.saveBrowser(b);
    return (200, await encode(key, 'paired', {'id': b.id, 'key': base64.encode(b.key)}));
  }

  Future<(int, String)> _ask(Map<String, Object?> j) async {
    final b = host.browsers.where((b) => b.id == j['id']).firstOrNull;
    if (b == null) return (401, '');
    final q = await decode(b.key, 'ask', j['d'] as String);
    final nonce = q['r'] as String, sent = q['t'] as int, now = DateTime.now().millisecondsSinceEpoch;
    _seen.removeWhere((_, t) => now - t > 300000);
    if ((now - sent).abs() > 120000 || _seen.containsKey(nonce)) return (400, '');
    _seen[nonce] = now;
    final site = plainHost(q['host'] as String? ?? '');
    final answer = switch (q['op']) {
      'list' => _list(site),
      'code' => await _code(b, q['account'] as String, site),
      'add' => await host.addFromPage(b, base64.decode(q['image'] as String)) ? const <String, Object?>{} : const {'error': 'noQr'},
      'forget' => await _forget(q['account'] as String, site),
      'bye' => const <String, Object?>{},
      _ => const {'error': 'unsupported'},
    };
    // Khoá trong lúc chờ người dùng trả lời thì thôi.
    if (host.locked) return (423, '');
    // Gắn câu trả lời với đúng câu hỏi, để không ai phát lại một câu trả lời cũ.
    final sealed = await encode(b.key, 'answer|$nonce', answer);
    if (q['op'] == 'bye') await host.removeBrowser(b.id);
    return (200, sealed);
  }

  Future<Map<String, Object?>> _forget(String id, String site) async {
    await host.forgetChoice(site, id);
    return const {};
  }

  Map<String, Object?> _list(String site) {
    final all = host.accounts, known = {for (final a in accountsFor(site, all, host.sites)) a.id}, chosen = host.sites[site] ?? const [];
    Map<String, Object?> brief(Account a) => {'id': a.id, 'title': a.title, 'name': a.issuer.isEmpty ? '' : a.name};
    return {
      'known': [for (final a in all) if (known.contains(a.id)) {...brief(a), if (chosen.contains(a.id)) 'chosen': true}],
      'others': [for (final a in all) if (!known.contains(a.id)) brief(a)],
    };
  }

  Future<Map<String, Object?>> _code(LinkedBrowser b, String id, String site) async {
    Account? find() => host.accounts.where((a) => a.id == id).firstOrNull;
    final asked = find();
    if (asked == null) return const {'error': 'gone'};
    if (!await host.approve(b, asked, site)) return const {'error': 'refused'};
    final a = host.locked ? null : find();
    if (a == null) return const {'error': 'gone'};
    final now = host.now(), left = remaining(a, now), period = Duration(seconds: a.period);
    // Sắp hết hạn thì đưa luôn mã kế tiếp, vì điền xong là hỏng.
    final next = left.inMilliseconds < 2000;
    await host.saveBrowser(b.usedAt(now));
    if (site.isNotEmpty && accountsFor(site, [a], host.sites).isEmpty) await host.rememberSite(site, a);
    return {'code': generateCode(a, next ? now.add(period) : now), 'left': (next ? left + period : left).inMilliseconds};
  }
}

String plainHost(String host) {
  final h = host.trim().toLowerCase();
  return h.startsWith('www.') ? h.substring(4) : h;
}

/// Tài khoản hợp với trang [site]: từng được người dùng chọn cho đúng trang này, hoặc trang là nơi đăng
/// nhập đã biết của dịch vụ. Không đoán theo tên miền gần giống, vì trang giả cũng gần giống.
List<Account> accountsFor(String site, List<Account> all, Map<String, List<String>> sites) {
  if (site.isEmpty) return const [];
  final chosen = sites[site] ?? const [], owners = [for (final s in services) if (s.ownsHost(site)) s];
  return [
    for (final a in all)
      if (chosen.contains(a.id) || owners.any((s) => s.matches(a.issuer)) || plainHost(a.issuer) == site) a,
  ];
}
