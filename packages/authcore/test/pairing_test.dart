import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:http/http.dart' as http;
import 'package:relay/relay.dart';
import 'package:test/test.dart';

Account acc(String issuer, int seed) =>
    Account(issuer: issuer, name: 'an', secret: Uint8List.fromList([seed, 2, 3, 4, 5, 6, 7, 8, 9, 10]));

class _Pipe implements PartLink {
  _Pipe(this.parts, this._out);
  @override
  final Stream<Uint8List> parts;
  final StreamController<Uint8List> _out;
  @override
  int get partSize => 180;
  @override
  Future<void> send(Uint8List part) async => _out.add(part);
  @override
  void close() => _out.close();
}

void main() {
  late RelayServer relay;
  late Directory dir;
  late String url;
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('relay');
    relay = RelayServer(storage: dir);
    await relay.start(InternetAddress.loopbackIPv4, 0);
    url = 'http://127.0.0.1:${relay.port}';
  });
  tearDown(() async {
    await relay.close();
    dir.deleteSync(recursive: true);
  });

  group('ghép nối', () {
    test('hai máy trao dữ liệu, cùng mã số, máy chủ chỉ thấy bản mã', () async {
      final host = await PairingHost.create(urls: ['http://127.0.0.1:1', url], name: 'Máy A');
      final text = '${host.offer}';
      expect(PairingOffer.looksLike(text), isTrue);
      final waiting = host.waitForGuest(const Duration(seconds: 20));
      final client = await PairingClient.connect(PairingOffer.parse(text), name: 'Điện thoại B');
      final guest = (await waiting)!;
      expect([guest.name, guest.code], ['Điện thoại B', client.code]);
      expect(client.code, matches(r'^\d{6}$'));
      expect([guest.quantumSafe, client.quantumSafe], [true, true]);
      final (fromB, fromA) = await (
        guest.exchange(PairingPayload([acc('GitHub', 1)], sync: {'provider': 'relay'}, password: 'mk')),
        client.receive().then((p) async {
          await client.send(PairingPayload([acc('Google', 2)]));
          return p;
        }),
      ).wait;
      expect([fromA.accounts.single.issuer, fromA.sync, fromA.password], ['GitHub', {'provider': 'relay'}, 'mk']);
      expect([fromB.accounts.single.issuer, fromB.sync], ['Google', null]);
      host.close();
      client.close();
    });

    test('gõ mã tay thay cho quét QR', () async {
      final near = RelayServer();
      await near.start(InternetAddress.loopbackIPv4, PairingCode.firstPort + 3);
      final host = await PairingHost.create(urls: ['http://127.0.0.1:${near.port}'], name: 'Máy A');
      final waiting = host.waitForGuest(const Duration(seconds: 20));
      final typed = '${host.code}'.toLowerCase().replaceAll('0', 'o').replaceAll('1', 'l').replaceAll('-', ' ');
      expect('${host.code}', matches(r'^[0-9A-Z]{5}-[0-9A-Z]{5}-[0-9A-Z]{4}$'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final offer = await PairingClient.lookup(PairingCode.parse(typed), mine: ['127.0.5.6']);
      expect('$offer', '${host.offer}');
      final client = await PairingClient.connect(offer, name: 'B');
      expect((await waiting)!.code, client.code);
      final other = PairingCode.create('http://127.0.0.1:${near.port}');
      await expectLater(PairingClient.lookup(other, mine: ['127.0.5.6']), throwsFormatException);
      expect(() => PairingCode.parse('ABC'), throwsFormatException);
      expect(PairingCode.create(null).urls(['192.168.1.2']), isEmpty);
      expect(PairingCode.parse('${PairingCode.create('http://192.168.31.254:47270')}').urls(['192.168.1.2', '10.0.0.1']),
          ['http://192.168.31.254:47270', 'http://10.0.31.254:47270']);
      host.close();
      client.close();
      await near.close();
    });

    test('gặp bản cũ không có ML-KEM thì vẫn ghép được; khoá ML-KEM bị tráo thì không', () async {
      final host = await PairingHost.create(urls: [url], name: 'A');
      final waiting = host.waitForGuest(const Duration(seconds: 20));
      final old = PairingOffer.parse('${host.offer}'.replaceFirst(RegExp('&m=[^&]+'), ''));
      final client = await PairingClient.connect(old, name: 'B'), guest = (await waiting)!;
      expect([guest.code, guest.quantumSafe, client.quantumSafe], [client.code, false, false]);
      host.close();
      final other = await PairingHost.create(urls: [url], name: 'A');
      unawaited(other.waitForGuest(const Duration(seconds: 3)));
      final swapped = PairingOffer.parse('${other.offer}'.replaceFirst(RegExp('&m=[^&]+'), '&m=${base64Url.encode(randomBytes(32)).replaceAll('=', '')}'));
      await expectLater(PairingClient.connect(swapped, name: 'B'), throwsFormatException);
      other.close();
    });

    test('ghép qua đường truyền chỉ chở mẩu nhỏ, như Bluetooth', () async {
      final a = StreamController<Uint8List>(), b = StreamController<Uint8List>();
      final box = MemoryMailbox();
      final host = await PairingHost.create(urls: const [], name: 'A', bluetooth: (id) async {
        serveMailbox(_Pipe(a.stream, b), box, id);
        return box;
      });
      final waiting = host.waitForGuest(const Duration(seconds: 20));
      Future<Mailbox?> find(String id) async => LinkMailbox(_Pipe(b.stream, a), id);
      expect(host.offer.bluetooth, isTrue);
      final client = await PairingClient.connect(PairingOffer.parse('${host.offer}'), name: 'B', bluetooth: find), guest = (await waiting)!;
      expect([client.code, client.quantumSafe], [guest.code, true]);
      final many = [for (var i = 0; i < 200; i++) acc('Dịch vụ $i', i)];
      final (fromB, fromA) = await (
        guest.exchange(PairingPayload(many)),
        client.receive().then((p) async {
          await client.send(PairingPayload([acc('Google', 2)]));
          return p;
        }),
      ).wait;
      expect([fromA.accounts.length, fromB.accounts.length], [200, 1]);
      host.close();
      client.close();
    });

    test('biết đường đang đi và tiến độ từng gói', () async {
      expect([for (final u in ['http://192.168.1.9:4000', 'http://10.0.0.2:80', url, 'https://relay.example']) HttpMailbox(u, 'ab' * 16, http.Client()).route],
          [PairingRoute.wifi, PairingRoute.wifi, PairingRoute.wifi, PairingRoute.internet]);
      final a = StreamController<Uint8List>(), b = StreamController<Uint8List>(), box = MemoryMailbox(), id = 'ab' * 16;
      final hostSaw = <(int, int, bool)>[], guestSaw = <(int, int, bool)>[];
      serveMailbox(_Pipe(a.stream, b), box, id, onProgress: (d, t, {required sending}) => hostSaw.add((d, t, sending)));
      final guest = LinkMailbox(_Pipe(b.stream, a), id, onProgress: (d, t, {required sending}) => guestSaw.add((d, t, sending)));
      await guest.put('hello', randomBytes(1000));
      expect(guestSaw.where((p) => p.$3).last, (1019, 1019, true));
      expect(hostSaw.where((p) => !p.$3).last, (1019, 1019, false));
      for (final saw in [hostSaw.where((p) => !p.$3), guestSaw.where((p) => p.$3)]) {
        final done = [for (final p in saw) p.$1];
        expect(done, [...done]..sort());
        expect(done.length, greaterThan(5));
      }
      // Hỏi sai mã số thì như không có gì, dù gói vẫn đang nằm đó.
      await box.put('reply', randomBytes(8));
      final c = StreamController<Uint8List>(), d = StreamController<Uint8List>();
      serveMailbox(_Pipe(c.stream, d), box, id);
      expect(await LinkMailbox(_Pipe(d.stream, c), 'cd' * 16).take('reply', wait: 0), isNull);
      expect(await guest.take('reply', wait: 0), hasLength(8));
      guest.close();
      await expectLater(LinkMailbox(_Pipe(const Stream.empty(), StreamController()), id).take('offer', wait: 0), throwsA(isA<RemoteException>()));
    });

    test('mã máy chỉ nhận khi đúng dạng', () async {
      for (final (sent, got) in [('ab' * 12, 'ab' * 12), ('AB' * 12, null), ('ab' * 40, null), ('../../x', null), (null, null)]) {
        final a = StreamController<Uint8List>(), b = StreamController<Uint8List>(), box = MemoryMailbox();
        final host = await PairingHost.create(urls: const [], name: 'A', bluetooth: (id) async {
          serveMailbox(_Pipe(a.stream, b), box, id);
          return box;
        });
        final waiting = host.waitForGuest(const Duration(seconds: 20));
        final client = await PairingClient.connect(host.offer, name: 'B', device: sent, bluetooth: (id) async => LinkMailbox(_Pipe(b.stream, a), id));
        final guest = (await waiting)!;
        expect([guest.device, guest.route], [got, PairingRoute.bluetooth]);
        final (_, fromA) = await (guest.exchange(PairingPayload([acc('A', 1)], device: sent)), client.receive().whenComplete(() => client.send(PairingPayload(const [])))).wait;
        expect([fromA.device, fromA.accounts.length], [got, 1]);
        host.close();
        client.close();
      }
    });

    test('mẩu bị mất, lặp hoặc khai quá lớn thì báo lỗi', () {
      final message = randomBytes(100), parts = PartCodec.split(message, 20).toList();
      Uint8List? join(Iterable<Uint8List> p) {
        final c = PartCodec();
        Uint8List? out;
        for (final x in p) {
          out = c.add(x);
        }
        return out;
      }

      expect(join(parts), message);
      expect(join(PartCodec.split(Uint8List(0), 20)), isEmpty);
      expect(() => join([...parts]..removeAt(2)), throwsFormatException);
      expect(() => join([parts[0], parts[1], ...parts.skip(1)]), throwsFormatException);
      expect(() => join([Uint8List.fromList([0x80, 0x7F, 0, 0, 0])]), throwsFormatException);
    });

    test('từ chối; mã chỉ dùng được một lần', () async {
      final host = await PairingHost.create(urls: [url], name: 'A');
      final waiting = host.waitForGuest(const Duration(seconds: 20));
      final client = await PairingClient.connect(host.offer, name: 'B');
      final refused = expectLater(client.receive(), throwsA(isA<PairingRefused>()));
      await (await waiting)!.refuse();
      await refused;
      await expectLater(PairingClient.connect(host.offer, name: 'C'), throwsA(isA<PairingExpired>()));
      host.close();
    });

    test('người không có mã QR không giả làm khách được', () async {
      final host = await PairingHost.create(urls: [url], name: 'A');
      final o = host.offer;
      final forged = PairingOffer(id: o.id, psk: randomBytes(32), publicKey: o.publicKey, urls: o.urls, name: o.name);
      final waiting = host.waitForGuest(const Duration(seconds: 1));
      await PairingClient.connect(forged, name: 'Kẻ gian');
      expect(await waiting, isNull);
      host.close();
    });

    test('không tới được máy nào thì báo rõ; mã hỏng hoặc trỏ ra HTTP công cộng bị từ chối', () async {
      final host = await PairingHost.create(urls: ['http://127.0.0.1:1'], name: 'A');
      await expectLater(PairingClient.connect(host.offer, name: 'B'), throwsA(isA<RemoteException>()));
      final good = '${host.offer}';
      for (final bad in [
        'htc2fa://pair?v=1',
        good.replaceFirst('v=1', 'v=9'),
        good.replaceFirst('i=', 'i=../'),
        good.replaceFirst(Uri.encodeQueryComponent('http://127.0.0.1:1'), Uri.encodeQueryComponent('http://ke-gian.example')),
      ]) {
        expect(() => PairingOffer.parse(bad), throwsFormatException, reason: bad);
      }
    });
  });

  group('kho đồng bộ', () {
    RelayStore open(Map<String, Object?> c) =>
        RelayStore(url: '$url/', id: c['id'] as String, secret: c['secret'] as String, key: c['key'] as String);

    test('hai máy cùng ghi không mất dữ liệu của nhau', () async {
      final group = RelayStore.newGroup(url);
      await syncOnce(store: open(group), local: [acc('GitHub', 1)], password: 'mk');
      final results = await Future.wait([
        syncOnce(store: open(group), local: [acc('Google', 2)], password: 'mk'),
        syncOnce(store: open(group), local: [acc('Zalo', 3)], password: 'mk'),
      ]);
      expect(results, hasLength(2));
      final last = await syncOnce(store: open(group), local: const [], password: 'mk');
      expect({for (final a in last.accounts) a.issuer}, {'GitHub', 'Google', 'Zalo'});
      final stored = latin1.decode(File('${dir.path}/${group['id']}').readAsBytesSync());
      expect(stored, isNot(contains('argon2id')), reason: 'máy chủ không có gì để dò mật khẩu sao lưu');
    });

    test('trạm chỉ giữ một nhóm thì từ chối nhóm khác', () async {
      final group = RelayStore.newGroup(url), hub = RelayServer(storage: dir, onlyGroup: group['id']! as String);
      await hub.start(InternetAddress.loopbackIPv4, 0);
      RelayStore on(Map<String, Object?> c) => RelayStore(
          url: 'http://127.0.0.1:${hub.port}', id: c['id']! as String, secret: c['secret']! as String, key: c['key']! as String);
      await on(group).write(Uint8List(3));
      expect((await on(group).read())!.bytes, hasLength(3));
      await expectLater(on(RelayStore.newGroup(url)).write(Uint8List(3)), throwsA(isA<RemoteException>()));
      // Trạm mở suốt ngày trong mạng nội bộ, nên không cho người lạ gửi nhờ gói ghép nối.
      final c = HttpClient(), r = await c.put('127.0.0.1', hub.port, '/v1/box/${'a' * 32}/data');
      r.add(Uint8List(3));
      expect((await r.close()).statusCode, 404);
      c.close();
      await hub.close();
    });

    test('gói gửi dở cũng tính vào trần bộ nhớ', () async {
      final small = RelayServer(memoryLimit: 1 << 20);
      await small.start(InternetAddress.loopbackIPv4, 0);
      Future<Socket> put(int i) async {
        final s = await Socket.connect('127.0.0.1', small.port);
        s
          ..write('PUT /v1/box/${'$i'.padLeft(32, '0')}/data HTTP/1.1\r\nhost: x\r\ncontent-length: ${4 << 20}\r\n\r\n')
          ..add(Uint8List(900000));
        await s.flush();
        return s;
      }

      final first = await put(1);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final second = await put(2);
      // Từ chối giữa chừng: báo 507, hoặc cắt luôn kết nối.
      expect(latin1.decode((await second.toList()).expand((x) => x).toList()), anyOf(isEmpty, startsWith('HTTP/1.1 507')));
      first.destroy();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final c = HttpClient(), r = await c.put('127.0.0.1', small.port, '/v1/box/${'3' * 32}/data');
      r.add(Uint8List(900000));
      expect((await r.close()).statusCode, 201, reason: 'bỏ dở thì phải trả lại chỗ');
      c.close();
      await small.close();
    });

    test('sai mật mã nhóm thì không đọc, không ghi được', () async {
      final group = RelayStore.newGroup(url);
      await syncOnce(store: open(group), local: [acc('GitHub', 1)], password: 'mk');
      final thief = open({...group, 'secret': 'x' * 64});
      await expectLater(thief.read(), throwsA(isA<RemoteException>()));
      await expectLater(thief.write(Uint8List(1)), throwsA(isA<RemoteException>()));
    });

    test('máy khác ghi là máy đang chờ biết ngay', () async {
      final store = open(RelayStore.newGroup(url));
      await store.write(utf8.encode('một'));
      final first = (await store.read())!;
      final clock = Stopwatch()..start(), waiting = store.changed(first.revision!);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await store.write(utf8.encode('hai'), previous: first);
      expect(await waiting, isTrue);
      expect(clock.elapsed, lessThan(const Duration(seconds: 3)));
      await expectLater(store.write(utf8.encode('ba'), previous: first), throwsA(isA<RemoteConflict>()));
    });

    test('giới hạn: đường dẫn lạ, tệp quá lớn, quá nhiều yêu cầu, tạo quá nhiều nhóm', () async {
      Future<int> put(String path, int size) async =>
          (await http.put(Uri.parse('$url$path'), headers: {'authorization': 'Bearer ${'s' * 64}', 'if-none-match': '*'}, body: Uint8List(size))).statusCode;
      expect(await put('/v1/sync/..%2F..%2Fetc', 1), 404);
      expect(await put('/v1/sync/${newId()}', maxSyncBytes + 1), 413);
      expect(await put('/v1/box/${newId()}/khac', 1), 404);
      final codes = [for (var i = 0; i < 21; i++) await put('/v1/sync/${newId()}', 1)];
      expect([codes.first, codes.last], [204, 429]);
      var last = 0;
      for (var i = 0; i < 240; i++) {
        last = (await http.get(Uri.parse('$url/v1/health'))).statusCode;
      }
      expect(last, 429);
    });
  });
}
