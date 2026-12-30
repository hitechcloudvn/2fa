import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:authcore/src/importers/csv.dart';
import 'package:http/http.dart' as http;
import 'package:relay/relay.dart';
import 'package:test/test.dart';

import 'vault_test.dart' show MemoryStore;

/// Mỗi bài ở đây là một lỗi từng có thật. Đừng nới lỏng khi sửa mã nguồn.
void main() {
  group('otpauth', () {
    const key = 'secret=JBSWY3DPEHPK3PXP';
    test('nhà cung cấp hay tên có dấu hai chấm, phần trăm: tạo rồi đọc lại vẫn nguyên', () {
      for (final (issuer, name) in [('Foo: Bar', 'an'), ('A:B', 'c:d'), ('100%', '50%25'), ('', 'chỉ tên'), ('C++', 'a+b@x.vn'), ('Đỗ', 'An & Bình?')]) {
        final a = Account(issuer: issuer, name: name, secret: base32Decode('JBSWY3DPEHPK3PXP')), b = parseOtpAuth(toOtpAuth(a));
        expect([b.issuer, b.name], [issuer, name]);
      }
      // Cả dấu hai chấm cũng bị mã hoá: vẫn tách được như cũ.
      expect([parseOtpAuth('otpauth://totp/GitHub%3Aan?$key').issuer, parseOtpAuth('otpauth://totp/GitHub%3A%20an?$key').name], ['GitHub', 'an']);
    });
    test('nhãn mã hoá sai UTF-8 vẫn nhận tài khoản', () {
      final a = parseOtpAuth('otpauth://totp/Caf%E9:an?$key&issuer=Caf%E9');
      expect([a.name, a.issuer], ['an', 'Caf%E9']);
    });
    test('chu kỳ 0 của HOTP được bỏ qua, của TOTP thì từ chối', () {
      expect(parseOtpAuth('otpauth://hotp/a?$key&counter=5&period=0').counter, 5);
      expect(() => parseOtpAuth('otpauth://totp/a?$key&period=0'), throwsFormatException);
    });
    test('số viết sai: báo bằng câu dễ hiểu', () {
      for (final q in ['period=30s', 'digits=99999999999999999999999', 'counter=x']) {
        expect(() => parseOtpAuth('otpauth://${q.startsWith('c') ? 'hotp' : 'totp'}/a?$key&$q'), throwsA(isA<FormatException>().having((e) => e.message, 'message', startsWith('Không phải số'))));
      }
      expect(() => parseOtpAuth('otpauth://hotp/a?$key&counter=-1'), throwsFormatException);
    });
    test('khoá hex có dấu hay chữ lạ bị từ chối', () {
      for (final bad in ['-1', '+a', 'zz', ' 1', 'abc']) {
        expect(() => hexDecode(bad), throwsA(isA<FormatException>().having((e) => e.message, 'message', 'Khoá hex không hợp lệ')), reason: bad);
      }
    });
  });

  group('chuyển từ Google', () {
    test('mã hỏng kiểu nào cũng là FormatException', () {
      for (final bad in [
        'otpauth-migration://offline?data=CAE%3D', // trường 1 là số thay vì gói con
        'otpauth-migration://offline?data=%zz',
        'otpauth-migration://offline?data=%E9',
        'otpauth-migration://offline?data=!!!',
        'otpauth-migration://offline?data=${Uri.encodeComponent(base64.encode([0x1A, 1, 65]))}',
        'otpauth-migration://[offline?data=AA',
      ]) {
        expect(() => parseMigration(bad), throwsFormatException, reason: bad);
      }
      final r = Random(1);
      for (var i = 0; i < 3000; i++) {
        final data = base64.encode([for (var k = r.nextInt(24); k > 0; k--) r.nextInt(4) == 0 ? r.nextInt(256) : r.nextInt(48)]);
        try {
          parseMigration('otpauth-migration://offline?data=${Uri.encodeComponent(data)}');
        } on FormatException {
          // Đúng kiểu lỗi.
        }
      }
    });
    test('một dòng hỏng không làm mất cả tệp', () async {
      final r = await importText('otpauth://totp/A:a?secret=JBSWY3DPEHPK3PXP\notpauth-migration://offline?data=CAE%3D');
      expect([r.accounts.length, r.errors.length], [1, 1]);
    });
    test('tên dài: mỗi mã vẫn vừa một ảnh QR, quét đủ thì đủ tài khoản', () {
      final list = [
        for (var i = 0; i < 25; i++) Account(issuer: 'Công ty trách nhiệm hữu hạn $i ${'ữ' * 60}', name: 'người.dùng.$i@${'ắ' * 60}.vn', secret: randomBytes(64)),
      ];
      final codes = buildMigration(list);
      expect(codes.map((c) => c.length).reduce(max), lessThan(2000));
      final back = [for (final c in codes) parseMigration(c)];
      expect([for (final b in back) b.index], [for (var i = 0; i < codes.length; i++) i]);
      expect({for (final b in back) b.size}, {codes.length});
      expect([for (final b in back) for (final a in b.accounts) a.issuer], [for (final a in list) a.issuer]);
      expect(buildMigration([for (var i = 0; i < 20; i++) Account(issuer: 'A$i', name: 'b', secret: randomBytes(20))]), hasLength(2));
      expect(buildMigration(const []), isEmpty);
    });
  });

  group('nhập tệp lẻ', () {
    test('danh sách địa chỉ có dấu phẩy ở dòng đầu', () async {
      final r = await importText('otpauth://totp/Acme,%20Inc:an?secret=JBSWY3DPEHPK3PXP&issuer=Acme,%20Inc\notpauth://totp/B:b?secret=JBSWY3DPEHPK3PXP');
      expect([for (final a in r.accounts) a.issuer], ['Acme, Inc', 'B']);
    });
    test('CSV: dấu ngoặc kép giữa ô không nuốt phần còn lại', () {
      expect(parseCsv('a,b\n27" LG,x\n"ô, có phẩy","nói ""ừ"""\ny,z'), [['a', 'b'], ['27" LG', 'x'], ['ô, có phẩy', 'nói "ừ"'], ['y', 'z']]);
    });
    test('CSV của Excel: UTF-16 và dấu chấm phẩy', () async {
      const csv = 'name;username;otpauth\r\nGitHub;an;JBSWY3DPEHPK3PXP\r\n';
      expect((await importText(csv)).accounts.single.name, 'an');
      final utf16 = Uint8List.fromList([0xFF, 0xFE, for (final c in csv.codeUnits) ...[c & 255, c >> 8]]);
      expect((await importBytes(utf16)).accounts.single.issuer, 'GitHub');
    });
    test('một mục hỏng không làm mất cả tệp', () async {
      final good = {'type': 'totp', 'name': 'an', 'issuer': 'A', 'info': {'secret': 'JBSWY3DPEHPK3PXP'}};
      final aegis = await importText(jsonEncode({'header': {}, 'db': {'entries': [good, {'type': 'totp', 'name': 'x'}, 'hỏng', null]}}));
      expect([aegis.accounts.length, aegis.errors.length], [1, 3]);
      final proton = await importText(jsonEncode({'entries': [{'content': {'uri': 'otpauth://totp/a?secret=JBSWY3DPEHPK3PXP'}}, {'note': 'x'}, 5]}));
      expect([proton.accounts.length, proton.errors.length], [1, 2]);
      final two = await importText(jsonEncode({'services': [{'name': 'A', 'secret': 'JBSWY3DPEHPK3PXP'}, {'name': 'B', 'secret': 'JBSWY3DPEHPK3PXP', 'otp': 'x'}]}));
      expect([two.accounts.length, two.errors.length], [1, 1]);
    });
    test('HOTP có chu kỳ 0 (Raivo, Stratum) vẫn nhập được', () async {
      final r = await importText(jsonEncode([
        {'kind': 'HOTP', 'timer': '0', 'issuer': 'A', 'account': 'a', 'secret': 'JBSWY3DPEHPK3PXP', 'digits': '6', 'counter': '3', 'algorithm': 'SHA1'}
      ]));
      expect([r.accounts.length, r.errors], [1, isEmpty]);
    });
  });

  test('tìm không dấu: chữ có dấu rời và chữ có dấu của các tiếng Latinh khác', () {
    expect(foldText('Ca\u0301 nha\u0302n \u0110u\u031Bo\u031B\u0300ng'), 'ca nhan duong');
    expect([foldText('Müller Straße'), foldText('Señor Çağ'), foldText('İstanbul ılık'), foldText('日本ガ 😀 ไทยน้ำ')], ['muller strasse', 'senor cag', 'istanbul ilik', '日本ガ 😀 ไทยน้ำ']);
  });

  test('gộp nhiều máy ngẫu nhiên: mọi máy về cùng một trạng thái, bộ đếm không lùi', () async {
    const pass = 'mật khẩu';
    final key = await DerivedKey.create(pass);
    for (var seed = 0; seed < 12; seed++) {
      final r = Random(seed), store = MemoryStore();
      var clock = 1700000000000, id = 0;
      final machines = List.generate(3, (_) => <Account>[]), peak = <String, int>{};
      Future<void> sync(int m) async => machines[m] = (await syncOnce(store: store, local: machines[m], password: pass, cached: key)).accounts;
      for (var step = 0; step < 40; step++) {
        final m = r.nextInt(3), list = machines[m];
        // Đồng hồ các máy lệch nhau tới hai giây.
        clock += r.nextInt(1500);
        final now = clock + (m - 1) * 2000;
        if (list.isEmpty || r.nextInt(8) == 0) {
          list.add(Account(id: '${id++}', issuer: 'i', name: 'n', secret: randomBytes(4), type: r.nextBool() ? OtpType.hotp : OtpType.totp, updatedAt: now));
          continue;
        }
        final i = r.nextInt(list.length), a = list[i];
        Account edit(Account x) => x.copyWith(updatedAt: max(now, a.updatedAt + 1));
        switch (r.nextInt(6)) {
          case 0 when !a.purged:
            list[i] = edit(a.copyWith(name: 'tên $step'));
          case 1 when a.type == OtpType.hotp && a.isActive:
            list[i] = edit(a.copyWith(counter: a.counter + 1));
            peak[a.id] = max(peak[a.id] ?? 0, a.counter + 1);
          case 2 when a.isActive:
            list[i] = edit(a.copyWith(deletedAt: () => DateTime.now().millisecondsSinceEpoch));
          case 3 when a.inTrash:
            list[i] = r.nextBool() ? edit(a.copyWith(deletedAt: () => null)) : edit(a).tombstone();
          default:
            if (store.bytes != null && r.nextInt(4) == 0) store.beforeWrite = () => store.rev++;
            await sync(m);
        }
      }
      for (final m in [0, 1, 2, 0, 1, 2]) {
        await sync(m);
      }
      expect(sameAccounts(machines[0], machines[1]) && sameAccounts(machines[1], machines[2]), isTrue, reason: 'seed $seed');
      for (final a in machines[0]) {
        if (!a.purged && a.type == OtpType.hotp) expect(a.counter, peak[a.id] ?? 0, reason: 'seed $seed');
        if (a.purged) expect(a.secret, isEmpty);
      }
      final writes = store.writes;
      await sync(0);
      expect(store.writes, writes, reason: 'đã giống nhau thì không ghi nữa');
    }
  });

  test('mã đổi đúng ở ranh giới chu kỳ, thời gian còn lại không bao giờ bằng 0', () {
    final a = Account(issuer: '', name: '', secret: utf8.encode('12345678901234567890'), digits: 8);
    String at(int ms) => generateCode(a, DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true));
    expect([at(59000), at(59999), at(60000) != at(59999), at(1111111109000)], ['94287082', '94287082', true, '07081804']);
  });

  test('WebDAV: máy chủ nén rồi đổi ETag vẫn ghi được', () async {
    // Apache bật mod_deflate thêm "-gzip" vào ETag của bản nén, rồi If-Match với thẻ đó luôn hỏng.
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var body = <int>[1, 2, 3], rev = 1;
    server.listen((q) async {
      final gzip = q.headers.value('accept-encoding')?.contains('gzip') ?? false;
      if (q.method == 'GET') {
        q.response.headers.set('etag', gzip ? '"$rev-gzip"' : '"$rev"');
        q.response.add(body);
      } else {
        final data = [for (final c in await q.toList()) ...c];
        if (q.headers.value('if-match') != '"$rev"') {
          q.response.statusCode = 412;
        } else {
          (body, rev) = (data, rev + 1);
        }
      }
      await q.response.close();
    });
    final store = WebDavStore(folder: 'http://127.0.0.1:${server.port}/', user: 'a', password: 'b');
    await store.write(Uint8List.fromList([9]), previous: await store.read());
    expect(body, [9]);
  });

  test('máy chủ chuyển tiếp: hỏi các hộp thư không có thật không chiếm chỗ của người khác', () async {
    final relay = RelayServer(maxBoxes: 3);
    await relay.start(InternetAddress.loopbackIPv4, 0);
    addTearDown(relay.close);
    HttpMailbox box(String id) => HttpMailbox('http://127.0.0.1:${relay.port}', id, http.Client());
    // Hai máy cùng chờ một hộp thật, một máy hết giờ trước: máy kia vẫn phải nhận được.
    final id = newId(), slow = box(id).take('hello', wait: 4), quick = box(id).take('hello', wait: 1);
    expect(await quick, isNull);
    await Future.wait([for (var i = 0; i < 2; i++) box(newId()).take('hello', wait: 1)]);
    final host = newId();
    await box(host).put('offer', Uint8List.fromList([1]));
    await box(id).put('hello', Uint8List.fromList([2]));
    expect([await slow, await box(host).take('offer')], [[2], [1]]);
  });

  group('ghép máy', () {
    test('mạng chập một nhịp lúc chờ không bỏ dở việc ghép', () async {
      var asked = 0;
      final mail = _Fake((slot) => ++asked < 3 ? throw RemoteException('rớt mạng') : Uint8List.fromList([7]));
      expect(await waitFor(mail, 'reply', const Duration(seconds: 30), pause: Duration.zero), [7]);
      asked = -1000;
      await expectLater(waitFor(mail, 'reply', const Duration(seconds: 30), pause: Duration.zero), throwsA(isA<RemoteException>()));
    });
    test('máy lạ gửi dồn dập qua Bluetooth: bị ngắt chứ không chiếm hết bộ nhớ', () async {
      final link = _Wire(), id = newId(), box = MemoryMailbox();
      serveMailbox(link, box, id);
      // Câu hỏi đầu còn đang chờ, các câu sau xếp hàng.
      final ask = Uint8List.fromList([2, 2, 20, ...hexDecode(id)]);
      for (var i = 0; i < 20; i++) {
        PartCodec.split(ask, 100).forEach(link.inbound.add);
      }
      await pumpEvents();
      expect(link.closed, isTrue);
    });
    test('mẩu rỗng lặp mãi bị từ chối', () {
      final c = PartCodec();
      expect(c.add(Uint8List.fromList([0x80, 0, 0, 0, 9])), isNull);
      expect(() => c.add(Uint8List.fromList([1])), throwsFormatException);
      expect(PartCodec().add(PartCodec.split(Uint8List(0), 20).single), isEmpty);
    });
    test('hộp thư đã đóng thì không nhận thêm', () async {
      final box = MemoryMailbox()..close();
      await expectLater(box.put('hello', Uint8List(1)), throwsA(isA<PairingExpired>()));
    });
    test('câu trả lời rỗng của máy mời giả là lỗi kết nối', () async {
      final link = _Wire(), mail = LinkMailbox(link, newId());
      final got = expectLater(mail.take('offer', wait: 0), throwsA(isA<RemoteException>()));
      await pumpEvents();
      PartCodec.split(Uint8List(0), 100).forEach(link.inbound.add);
      await got;
    });
  });
}

Future<void> pumpEvents() => Future<void>.delayed(const Duration(milliseconds: 50));

class _Fake implements Mailbox {
  _Fake(this.answer);
  final Uint8List? Function(String slot) answer;
  @override
  PairingRoute get route => PairingRoute.internet;
  @override
  Future<void> put(String slot, Uint8List bytes) async {}
  @override
  Future<Uint8List?> take(String slot, {int wait = 20}) async => answer(slot);
  @override
  void close() {}
}

class _Wire implements PartLink {
  final inbound = StreamController<Uint8List>();
  bool closed = false;
  @override
  int get partSize => 100;
  @override
  Stream<Uint8List> get parts => inbound.stream;
  @override
  Future<void> send(Uint8List part) async {}
  @override
  void close() => closed = true;
}
