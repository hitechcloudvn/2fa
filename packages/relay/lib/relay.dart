/// Máy chủ chuyển tiếp. Ứng dụng tự mở một bản trong mạng nội bộ khi ghép hai máy; `bin/server.dart`
/// chạy chính bản này trên Internet, thêm phần lưu kho đồng bộ.
///
/// Máy chủ không có khoá giải mã, không biết ai là chủ dữ liệu và không ghi nội dung vào nhật ký.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

const maxBoxBytes = 4 << 20, maxSyncBytes = 2 << 20;
const boxLifetime = Duration(minutes: 10), bodyTime = Duration(minutes: 2);

class _Reject implements Exception {
  _Reject(this.status);
  final int status;
}

/// Ngăn chứa một gói tin, mất sau khi đọc hoặc sau [boxLifetime]. Riêng ngăn `offer` đọc lại được, vì
/// máy khách hỏi qua nhiều đường cùng lúc.
class _Slot {
  Uint8List? bytes;
  bool used = false;
  int waiting = 0;
  final arrived = Completer<void>();
}

class _Box {
  final created = Stopwatch()..start();
  final slots = <String, _Slot>{};
  int get size => slots.values.fold(0, (n, s) => n + (s.bytes?.length ?? 0));
}

class RelayServer {
  /// [storage] là nơi lưu kho đồng bộ. Null thì chỉ chuyển gói ghép nối, dùng trong mạng nội bộ.
  /// [trustProxy] lấy địa chỉ máy khách từ `X-Forwarded-For`, chỉ bật khi đứng sau proxy của mình.
  /// [onlyGroup] chỉ nhận đúng một nhóm, để người lạ cùng mạng không ghi được gì vào máy.
  RelayServer(
      {this.storage, this.onlyGroup, this.trustProxy = false, this.memoryLimit = 256 << 20, this.requestsPerMinute = 240, this.newGroupsPerHour = 20, this.maxBoxes = 5000});

  final Directory? storage;
  final bool trustProxy;
  final String? onlyGroup;
  final int memoryLimit, requestsPerMinute, newGroupsPerHour, maxBoxes;

  final _boxes = <String, _Box>{};
  final _hits = <String, int>{}, _created = <String, int>{};
  final _changed = <String, Set<Completer<void>>>{};
  final _writing = <String, Future<void>>{};
  final _timers = <Timer>[];
  HttpServer? _server;

  int get port => _server!.port;

  Future<void> start(InternetAddress address, int port) async {
    final server = _server = await HttpServer.bind(address, port);
    server.idleTimeout = const Duration(seconds: 75);
    _timers.addAll([
      Timer.periodic(const Duration(minutes: 1), (_) {
        _hits.clear();
        _boxes.removeWhere((_, b) => b.created.elapsed > boxLifetime);
      }),
      Timer.periodic(const Duration(hours: 1), (_) => _created.clear()),
    ]);
    server.listen((r) => unawaited(_handle(r)), onError: (Object _) {});
  }

  Future<void> close() async {
    for (final t in _timers) {
      t.cancel();
    }
    _boxes.clear();
    await _server?.close(force: true);
  }

  Future<void> _handle(HttpRequest r) async {
    final out = r.response;
    out.headers
      ..set('cache-control', 'no-store')
      ..set('x-content-type-options', 'nosniff');
    try {
      final client = _client(r);
      if ((_hits[client] = (_hits[client] ?? 0) + 1) > requestsPerMinute) throw _Reject(429);
      final wait = Duration(seconds: (int.tryParse(r.uri.queryParameters['wait'] ?? '') ?? 0).clamp(0, 25));
      switch (r.uri.pathSegments) {
        case ['v1', 'health'] when r.method == 'GET':
          out.write('ok');
        case ['v1', 'box', final id, final slot] when onlyGroup == null && _isId(id) && const {'offer', 'hello', 'reply', 'data'}.contains(slot):
          await _box(r, id, slot, wait);
        case ['v1', 'sync', final id] when storage != null && _isId(id) && (onlyGroup ?? id) == id:
          await _sync(r, id, wait, client);
        default:
          throw _Reject(404);
      }
    } on _Reject catch (e) {
      out.statusCode = e.status;
    } on Object {
      try {
        out.statusCode = 500;
      } on StateError {
        // Đã gửi phần đầu, không đổi mã được nữa.
      }
    }
    await out.close().catchError((Object _) {});
  }

  String _client(HttpRequest r) {
    final forwarded = trustProxy ? r.headers.value('x-forwarded-for')?.split(',').last.trim() : null;
    return forwarded ?? r.connectionInfo?.remoteAddress.address ?? '';
  }

  /// Mã 128 bit do ứng dụng sinh ngẫu nhiên. Cũng là tên tệp, nên không cho ký tự nào khác.
  static bool _isId(String s) => RegExp(r'^[0-9a-f]{32}$').hasMatch(s);

  /// Số byte đang nhận dở của mọi máy khách.
  int _incoming = 0;
  int get _held => _boxes.values.fold(0, (n, b) => n + b.size);

  /// Phần đang nhận dở cũng tính vào [memoryLimit], và cả gói phải tới trong [bodyTime], để không ai giữ được bộ nhớ
  /// bằng cách gửi nhỏ giọt.
  Future<Uint8List> _body(HttpRequest r, int limit) async {
    if (r.contentLength > limit) throw _Reject(413);
    final b = BytesBuilder(copy: false), age = Stopwatch()..start(), held = _held;
    var got = 0;
    try {
      await for (final chunk in r.timeout(const Duration(seconds: 30))) {
        b.add(chunk);
        got += chunk.length;
        _incoming += chunk.length;
        if (got > limit) throw _Reject(413);
        if (held + _incoming > memoryLimit) throw _Reject(507);
        if (age.elapsed > bodyTime) throw _Reject(408);
      }
      return b.takeBytes();
    } finally {
      _incoming -= got;
    }
  }

  // Ghép nối: mỗi ngăn ghi một lần, đọc một lần.
  Future<void> _box(HttpRequest r, String id, String name, Duration wait) async {
    if (r.method == 'PUT') {
      final bytes = await _body(r, maxBoxBytes);
      if (!_boxes.containsKey(id) && _boxes.length >= maxBoxes) throw _Reject(507);
      if (_held + _incoming + bytes.length > memoryLimit) throw _Reject(507);
      final slot = _boxes.putIfAbsent(id, _Box.new).slots.putIfAbsent(name, _Slot.new);
      if (slot.used) throw _Reject(409);
      slot
        ..used = true
        ..bytes = bytes
        ..arrived.complete();
      r.response.statusCode = 201;
      return;
    }
    if (r.method != 'GET') throw _Reject(405);
    var slot = _boxes[id]?.slots[name];
    if (slot?.bytes == null && wait > Duration.zero) {
      if (!_boxes.containsKey(id) && _boxes.length >= maxBoxes) throw _Reject(507);
      final box = _boxes.putIfAbsent(id, _Box.new);
      slot = box.slots.putIfAbsent(name, _Slot.new);
      slot.waiting++;
      if (!slot.used) await slot.arrived.future.timeout(wait, onTimeout: () {});
      slot.waiting--;
      // Chưa ai gửi gì và không còn ai chờ thì bỏ hộp đi, kẻo hỏi bừa vài nghìn mã số là hết chỗ cho người khác.
      if (box.slots.values.every((s) => !s.used && s.waiting == 0) && identical(_boxes[id], box)) _boxes.remove(id);
    }
    final bytes = slot?.bytes;
    if (bytes == null) {
      r.response.statusCode = 204;
      return;
    }
    if (name != 'offer') slot!.bytes = null;
    r.response.add(bytes);
  }

  // Kho đồng bộ: một tệp mỗi nhóm, ghi có điều kiện để hai máy không đè nhau.
  Future<void> _sync(HttpRequest r, String id, Duration wait, String client) async {
    final secret = r.headers.value('authorization')?.replaceFirst('Bearer ', '') ?? '';
    if (secret.length < 32) throw _Reject(401);
    final proof = sha256.convert(utf8.encode('$id:$secret')).toString();
    final file = File('${storage!.path}/$id');
    switch (r.method) {
      case 'GET':
        var data = await _read(file, proof);
        final known = r.headers.value('if-none-match');
        if (data != null && known == _etag(data) && wait > Duration.zero) {
          final c = Completer<void>();
          final waiting = _changed.putIfAbsent(id, () => {})..add(c);
          await c.future.timeout(wait, onTimeout: () {});
          waiting.remove(c);
          if (waiting.isEmpty) _changed.remove(id);
          data = await _read(file, proof);
        }
        if (data == null) throw _Reject(404);
        r.response.headers.set('etag', _etag(data));
        known == _etag(data) ? r.response.statusCode = 304 : r.response.add(data);
      case 'PUT':
        final bytes = await _body(r, maxSyncBytes);
        // Xếp hàng theo nhóm, để bước so phiên bản và bước ghi không bị máy khác chen vào.
        final before = _writing[id], done = Completer<void>();
        _writing[id] = done.future;
        try {
          await before;
          final current = await _read(file, proof);
          final match = r.headers.value('if-match'), isNew = r.headers.value('if-none-match') == '*';
          if (current == null ? !isNew : match != _etag(current)) throw _Reject(412);
          if (current == null && (_created[client] = (_created[client] ?? 0) + 1) > newGroupsPerHour) throw _Reject(429);
          final tmp = File('${file.path}.tmp');
          await tmp.writeAsBytes([...utf8.encode('$proof\n'), ...bytes], flush: true);
          await tmp.rename(file.path);
          r.response.headers.set('etag', _etag(bytes));
          r.response.statusCode = 204;
        } finally {
          done.complete();
          if (_writing[id] == done.future) unawaited(_writing.remove(id));
        }
        for (final c in {...?_changed[id]}) {
          if (!c.isCompleted) c.complete();
        }
      case 'DELETE':
        if (await _read(file, proof) == null) throw _Reject(404);
        await file.delete();
        r.response.statusCode = 204;
      default:
        throw _Reject(405);
    }
  }

  static String _etag(Uint8List b) => '"${sha256.convert(b)}"';

  /// Dòng đầu của tệp là dấu của mật mã nhóm, phần còn lại là dữ liệu.
  static Future<Uint8List?> _read(File f, String proof) async {
    final Uint8List all;
    try {
      all = await f.readAsBytes();
    } on PathNotFoundException {
      return null;
    }
    var diff = 0;
    for (var i = 0; i < 64; i++) {
      diff |= all[i] ^ proof.codeUnitAt(i);
    }
    if (diff != 0) throw _Reject(403);
    return Uint8List.sublistView(all, 65);
  }
}
