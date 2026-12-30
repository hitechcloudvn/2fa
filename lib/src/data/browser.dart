import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:flutter/foundation.dart';

import '../platform/bridge.dart';
import '../platform/qr_image.dart';
import 'activity.dart';
import 'settings.dart';
import 'vault.dart';

/// Mở cổng 127.0.0.1 cho tiện ích trình duyệt, chỉ khi người dùng đã kết nối một trình duyệt. Danh sách
/// trình duyệt nằm trong kho mã hoá, chỉ ở máy này.
class BrowserService extends ChangeNotifier implements BrowserLinkHost {
  BrowserService(this.vault, this.settings) {
    if (isDesktop && settings.browserLink) unawaited(_start());
    vault.addListener(_onVault);
  }

  final Vault vault;
  final Settings settings;
  late final BrowserLink _link = BrowserLink(this);
  HttpServer? _server;
  bool _asking = false, _closed = false;

  /// Lượt vừa được đồng ý. Trang không có ô nhập mã thì người dùng mở lại tiện ích để chép, không phải hỏi nữa.
  (String, Stopwatch)? _approved;
  Future<void> _starting = Future.value();

  /// Hỏi người dùng trên màn hình. Giao diện gắn vào.
  Future<bool> Function(String browser, Account account, String site)? onAsk;

  /// Có mã QR từ trang web gửi sang. Giao diện gắn vào, luôn để người dùng xem lại.
  void Function(String text)? onFound;

  /// Gọi mỗi lần trình duyệt lấy mã: người dùng vẫn đang ngồi ở máy.
  VoidCallback? onUsed;

  static const ports = [47280, 47281, 47282, 47283, 47284];
  /// Đủ cho ảnh chụp một trang web trên màn hình 4K, tính cả hai lớp Base64.
  static const _maxBody = 16 << 20;
  static const _browsers = 'browsers', _sites = 'browserSites';

  LinkCode? get pending => _link.pending;

  @override
  void dispose() {
    _closed = true;
    vault.removeListener(_onVault);
    unawaited(_server?.close(force: true));
    super.dispose();
  }

  void _onVault() {
    // Khoá thì bỏ luôn mã kết nối đang chờ.
    if (locked) _link.pending = _approved = null;
    notifyListeners();
  }

  Future<void> _start() => _starting = _starting.then((_) async {
        for (final port in ports) {
          if (_server != null || _closed) return;
          try {
            _server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
          } on SocketException {
            continue; // Cổng đang bận, thường do một người dùng khác trên cùng máy.
          }
          _server!.listen((r) => unawaited(_handle(r)), onError: (Object _) {});
        }
      });

  Future<void> _stop() async {
    final s = _server;
    _server = null;
    await s?.close(force: true);
  }

  /// Tạo mã kết nối mới. Trả về false nếu không mở được cổng nào.
  Future<bool> invite() async {
    await _start();
    if (_server == null) return false;
    _link.pending = LinkCode();
    notifyListeners();
    return true;
  }

  Future<void> cancelInvite() async {
    _link.pending = null;
    if (!locked && browsers.isEmpty) await _stop();
  }

  Future<void> _handle(HttpRequest r) async {
    final out = r.response;
    out.headers
      ..set('cache-control', 'no-store')
      ..set('x-content-type-options', 'nosniff');
    try {
      final origin = r.headers.value('origin');
      // Trang web luôn gửi kèm Origin của nó. Kiểm tra Host để chặn tên miền lạ trỏ về 127.0.0.1.
      final trusted = r.headers.host == '127.0.0.1' &&
          (origin == null || RegExp(r'^(chrome|moz|safari-web)-extension://').hasMatch(origin));
      if (!trusted) {
        out.statusCode = 403;
      } else if (r.method != 'POST') {
        out.statusCode = 405;
      } else {
        final body = BytesBuilder(copy: false);
        await for (final chunk in r.timeout(const Duration(seconds: 10))) {
          body.add(chunk);
          if (body.length > _maxBody) throw const FormatException();
        }
        final (status, text) = await _link.handle(r.uri.path, utf8.decode(body.takeBytes()));
        out.statusCode = status;
        out.write(text);
      }
    } on Object {
      try {
        out.statusCode = 400;
      } on StateError {
        // Đã gửi phần đầu, không đổi mã được nữa.
      }
    }
    await out.close().catchError((Object _) {});
  }

  // Phần dưới đây phục vụ BrowserLink.

  @override
  bool get locked => vault.status != VaultStatus.unlocked;

  @override
  List<LinkedBrowser> get browsers => [
        for (final j in vault.localValue(_browsers) as List? ?? const []) LinkedBrowser.fromJson((j as Map).cast()),
      ];

  @override
  Future<void> saveBrowser(LinkedBrowser b) async {
    final list = browsers, at = list.indexWhere((x) => x.id == b.id);
    at < 0 ? list.add(b) : list[at] = b;
    await vault.setLocal(_browsers, [for (final x in list) x.toJson()]);
    if (at >= 0) {
      onUsed?.call();
      return;
    }
    settings.browserLink = true;
    await vault.record(Event.browser, b.name);
  }

  @override
  Future<void> removeBrowser(String id) async {
    await vault.setLocal(_browsers, [for (final b in browsers) if (b.id != id) b.toJson()]);
    if (browsers.isNotEmpty) return;
    settings.browserLink = false;
    await _stop();
  }

  @override
  List<Account> get accounts => [for (final a in vault.accounts) if (!a.hidden && a.isTimeBased) a];

  @override
  Map<String, List<String>> get sites => {
        for (final e in (vault.localValue(_sites) as Map? ?? const {}).entries) e.key as String: (e.value as List).cast<String>(),
      };

  @override
  Future<void> rememberSite(String host, Account a) =>
      vault.setLocal(_sites, {...sites, host: {...?sites[host], a.id}.toList()});

  Future<void> forgetSite(String host) => vault.setLocal(_sites, sites..remove(host));

  @override
  Future<void> forgetChoice(String host, String account) async {
    final all = sites, left = [for (final id in all[host] ?? const <String>[]) if (id != account) id];
    if (!all.containsKey(host)) return;
    left.isEmpty ? all.remove(host) : all[host] = left;
    await vault.setLocal(_sites, all);
  }

  @override
  Future<bool> approve(LinkedBrowser b, Account a, String host) async {
    if (!settings.browserAsk) return true;
    final ask = onAsk, key = '${b.id} ${a.id} $host';
    if (_approved case (final k, final age) when k == key && age.elapsed < const Duration(minutes: 1)) return true;
    if (ask == null || _asking) return false;
    _asking = true;
    try {
      final ok = await ask(b.name, a, host);
      if (ok) _approved = (key, Stopwatch()..start());
      return ok;
    } finally {
      _asking = false;
    }
  }

  @override
  Future<bool> addFromPage(LinkedBrowser b, Uint8List image) async {
    final text = await decodeQrImage(image);
    if (text == null || !RegExp('^otpauth(-migration)?://').hasMatch(text)) return false;
    onUsed?.call();
    onFound?.call(text);
    return true;
  }

  @override
  DateTime now() => DateTime.now().add(Duration(milliseconds: settings.clockOffset));
}
