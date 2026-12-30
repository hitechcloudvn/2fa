import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'base32.dart';
import 'messages.dart';
import 'remote/remote_store.dart';

class PairingExpired implements Exception {
  @override
  String toString() => tr('Mã ghép nối đã hết hạn, hãy tạo mã mới', 'The pairing code has expired, please create a new one');
}

/// Hộp thư của một lần ghép máy. Mỗi ngăn ghi một lần, đọc một lần, riêng `offer` đọc lại được.
abstract interface class Mailbox {
  /// Ném [PairingExpired] nếu ngăn này đã có máy khác dùng.
  Future<void> put(String slot, Uint8List bytes);

  /// Null khi hết [wait] giây mà chưa có gì.
  Future<Uint8List?> take(String slot, {int wait = 20});
  void close();
}

/// Hộp thư trên máy chủ chuyển tiếp, trong mạng nội bộ hoặc trên Internet.
class HttpMailbox implements Mailbox {
  HttpMailbox(this.url, this.id, this._client);
  final String url, id;
  final http.Client _client;

  Uri _uri(String slot, [int wait = 0]) => Uri.parse('$url/v1/box/$id/$slot${wait == 0 ? '' : '?wait=$wait'}');

  @override
  Future<void> put(String slot, Uint8List bytes) async {
    try {
      await send(_client, bodyRequest('PUT', _uri(slot), const {}, bytes));
    } on RemoteConflict {
      throw PairingExpired();
    }
  }

  @override
  Future<Uint8List?> take(String slot, {int wait = 20}) async {
    final r = await send(_client, bodyRequest('GET', _uri(slot, wait), const {}));
    return r.statusCode == 204 ? null : r.bodyBytes;
  }

  @override
  void close() => _client.close();
}

class _Slot {
  Uint8List? bytes;
  final arrived = Completer<void>();
}

/// Hộp thư nằm ngay trong bộ nhớ của máy mời, cho máy khách tới qua Bluetooth.
class MemoryMailbox implements Mailbox {
  final _slots = <String, _Slot>{};
  bool _closed = false;

  @override
  Future<void> put(String slot, Uint8List bytes) async {
    final s = _slots.putIfAbsent(slot, _Slot.new);
    if (_closed || s.arrived.isCompleted) throw PairingExpired();
    s
      ..bytes = bytes
      ..arrived.complete();
  }

  @override
  Future<Uint8List?> take(String slot, {int wait = 20}) async {
    if (_closed) throw PairingExpired();
    final s = _slots.putIfAbsent(slot, _Slot.new);
    if (s.bytes == null && wait > 0 && !s.arrived.isCompleted) await s.arrived.future.timeout(Duration(seconds: wait), onTimeout: () {});
    final b = s.bytes;
    if (slot != 'offer') s.bytes = null;
    return b;
  }

  /// Ai đang chờ thì được thả ra ngay.
  @override
  void close() {
    _closed = true;
    for (final s in _slots.values) {
      s.bytes = null;
      if (!s.arrived.isCompleted) s.arrived.complete();
    }
  }
}

/// Một đường truyền hai chiều chỉ chở được từng mẩu nhỏ, đúng thứ tự: Bluetooth năng lượng thấp.
abstract interface class PartLink {
  /// Số byte tối đa của một mẩu.
  int get partSize;
  Stream<Uint8List> get parts;
  Future<void> send(Uint8List part);
  void close();
}

const _slotNames = ['offer', 'hello', 'reply', 'data'];
const _put = 1, _take = 2, _found = 0, _nothing = 1, _taken = 2;

/// Lớn nhất một gói qua Bluetooth, bằng trần của máy chủ chuyển tiếp.
const maxLinkMessage = 4 << 20;

/// Cắt gói thành mẩu và ghép lại. Mẩu đầu mang độ dài cả gói, mẩu nào cũng mang số thứ tự: mất hay lặp một mẩu là
/// phát hiện được ngay thay vì ghép ra dữ liệu hỏng.
class PartCodec {
  static const _first = 0x80;
  BytesBuilder? _body;
  int _length = 0, _next = 0;

  static Iterable<Uint8List> split(Uint8List message, int size) sync* {
    var at = 0, n = 0;
    do {
      final head = n == 0 ? 5 : 1, take = message.length - at < size - head ? message.length - at : size - head;
      final part = Uint8List(head + take);
      part[0] = (n == 0 ? _first : 0) | n & 0x7F;
      if (n == 0) ByteData.sublistView(part).setUint32(1, message.length);
      part.setRange(head, head + take, message, at);
      at += take;
      n++;
      yield part;
    } while (at < message.length);
  }

  /// Trả về cả gói khi đủ mẩu, null khi còn thiếu. Ném [FormatException] khi sai thứ tự hoặc quá lớn.
  Uint8List? add(Uint8List part) {
    if (part.isEmpty) throw const FormatException('part');
    var from = 1;
    if (part[0] & _first != 0) {
      if (part.length < 5) throw const FormatException('part');
      _length = ByteData.sublistView(part).getUint32(1);
      if (_length > maxLinkMessage) throw const FormatException('part');
      _body = BytesBuilder(copy: false);
      _next = 0;
      from = 5;
    }
    final body = _body;
    if (body == null || part[0] & 0x7F != _next & 0x7F) throw const FormatException('part');
    _next++;
    // Mẩu nối mà rỗng thì chẳng bao giờ xong, chỉ tốn bộ nhớ.
    if (from == 1 && part.length == 1) throw const FormatException('part');
    body.add(Uint8List.sublistView(part, from));
    if (body.length > _length) throw const FormatException('part');
    if (body.length < _length) return null;
    _body = null;
    return body.takeBytes();
  }
}

/// Máy mời: trả lời máy khách ở đầu kia của [link] bằng nội dung trong [box]. [id] là mã số lời mời, hỏi sai mã số
/// thì coi như không có gì. Máy khách thật hỏi xong câu này mới tới câu sau, nên hỏi dồn là phá: ngắt luôn, kẻo hàng chờ
/// phình ra không giới hạn.
void serveMailbox(PartLink link, Mailbox box, String id) {
  final codec = PartCodec(), mine = hexDecode(id);
  var working = Future<void>.value();
  var waiting = 0;

  Future<void> answer(Uint8List m) async {
    var status = _nothing;
    Uint8List? body;
    if (m.length >= 19 && m[1] < _slotNames.length && _equal(Uint8List.sublistView(m, 3, 19), mine)) {
      final slot = _slotNames[m[1]];
      // Máy khách chỉ được gửi vào ngăn của khách và đọc ngăn của chủ.
      if (m[0] == _put && (slot == 'hello' || slot == 'data')) {
        try {
          await box.put(slot, m.sublist(19));
          status = _found;
        } on PairingExpired {
          status = _taken;
        }
      } else if (m[0] == _take && (slot == 'offer' || slot == 'reply')) {
        try {
          body = await box.take(slot, wait: m[2].clamp(0, 25));
          if (body != null) status = _found;
        } on PairingExpired {
          status = _taken;
        }
      }
    }
    for (final p in PartCodec.split(Uint8List.fromList([status, ...?body]), link.partSize)) {
      await link.send(p);
    }
  }

  link.parts.listen((p) {
    final Uint8List? m;
    try {
      m = codec.add(p);
    } on FormatException {
      return link.close();
    }
    if (m == null) return;
    if (waiting >= 2) return link.close();
    waiting++;
    working = working.then((_) => answer(m!)).catchError((Object _) => link.close()).whenComplete(() => waiting--);
  }, onError: (Object _) {});
}

bool _equal(Uint8List a, Uint8List b) {
  var diff = a.length ^ b.length;
  for (var i = 0; i < a.length && i < b.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

/// Máy khách: hộp thư ở đầu kia của [_link].
class LinkMailbox implements Mailbox {
  LinkMailbox(this._link, this.id) {
    _link.parts.listen((p) {
      try {
        final m = _codec.add(p);
        if (m != null) _answer?.complete(m);
        if (m != null) _answer = null;
      } on FormatException catch (e) {
        _fail(e);
      }
    }, onError: _fail, onDone: () => _fail(null));
  }
  final PartLink _link;
  final String id;
  final _codec = PartCodec();
  Completer<Uint8List>? _answer;
  Future<void> _before = Future.value();
  bool _broken = false;

  static RemoteException _lost() => RemoteException(tr('Mất kết nối Bluetooth. Hãy để hai máy gần nhau rồi thử lại.', 'The Bluetooth connection was lost. Keep the devices close and try again.'));

  void _fail(Object? _) {
    _broken = true;
    _answer?.completeError(_lost());
    _answer = null;
  }

  Future<Uint8List> _ask(int op, String slot, int wait, [Uint8List? body]) {
    final done = _before.then((_) async {
      if (_broken) throw _lost();
      final answer = _answer = Completer<Uint8List>();
      // Lỗi có thể tới trong lúc còn đang gửi, khi chưa ai chờ.
      answer.future.ignore();
      final message = Uint8List.fromList([op, _slotNames.indexOf(slot), wait, ...hexDecode(id), ...?body]);
      try {
        for (final p in PartCodec.split(message, _link.partSize)) {
          await _link.send(p);
        }
        final r = await answer.future.timeout(Duration(minutes: 2, seconds: wait));
        return r.isEmpty ? throw const FormatException('answer') : r;
      } on RemoteException {
        rethrow;
      } on Exception {
        _broken = true;
        throw _lost();
      }
    });
    _before = done.then((_) {}, onError: (Object _) {});
    return done;
  }

  @override
  Future<void> put(String slot, Uint8List bytes) async {
    if ((await _ask(_put, slot, 0, bytes))[0] != _found) throw PairingExpired();
  }

  @override
  Future<Uint8List?> take(String slot, {int wait = 20}) async {
    final r = await _ask(_take, slot, wait.clamp(0, 25));
    if (r[0] == _taken) throw PairingExpired();
    return r[0] == _found ? r.sublist(1) : null;
  }

  @override
  void close() => _link.close();
}
