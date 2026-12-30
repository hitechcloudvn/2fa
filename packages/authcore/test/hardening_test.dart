import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:authcore/src/importers/sqlite_reader.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

Uint8List file(Object j) => utf8.encode(jsonEncode(j));

Map<String, Object?> aegis({int n = 32768, int r = 8, int p = 1}) => {
      'version': 1,
      'header': {
        'slots': [
          {'type': 1, 'n': n, 'r': r, 'p': p, 'salt': '00' * 32, 'key': '00' * 32, 'key_params': {'nonce': '00' * 12, 'tag': '00' * 16}}
        ],
        'params': {'nonce': '00' * 12, 'tag': '00' * 16},
      },
      'db': 'AAAA',
    };

Map<String, Object?> ente({int mem = 1 << 26, int ops = 2}) => {
      'version': 1,
      'kdfParams': {'memLimit': mem, 'opsLimit': ops, 'salt': base64.encode(Uint8List(16))},
      'encryptedData': base64.encode(Uint8List(64)),
      'encryptionNonce': base64.encode(Uint8List(24)),
    };

Map<String, Object?> bitwarden({int memory = 64, int iterations = 3, int lanes = 4}) => {
      'encrypted': true,
      'passwordProtected': true,
      'salt': 'x',
      'kdfType': 1,
      'kdfMemory': memory,
      'kdfIterations': iterations,
      'kdfParallelism': lanes,
      'encKeyValidation_DO_NOT_EDIT': '2.a|b|c',
      'data': '2.AAAA|AAAA|AAAA',
    };

void main() {
  group('tệp nhập cố ý đòi quá nhiều tài nguyên bị từ chối ngay', () {
    for (final (name, j) in [
      ('Aegis p', aegis(p: 1 << 20)),
      ('Aegis n tràn số', aegis(n: 1 << 57, r: 1)),
      ('Aegis n không phải luỹ thừa của 2', aegis(n: 32767)),
      ('Aegis r', aegis(r: 1 << 20)),
      ('Ente số vòng', ente(ops: 1 << 30)),
      ('Ente bộ nhớ', ente(mem: 1 << 40)),
      ('Ente bộ nhớ âm', ente(mem: -1)),
      ('Bitwarden số vòng', bitwarden(iterations: 1 << 30)),
      ('Bitwarden bộ nhớ', bitwarden(memory: 1 << 45)),
      ('Bitwarden số luồng', bitwarden(lanes: 1 << 20)),
    ]) {
      test(name, () async {
        await expectLater(
            importBytes(file(j), password: 'x').timeout(const Duration(seconds: 3)), throwsA(isA<FormatException>()));
      });
    }
  });

  test('tham số Argon2 do máy chủ đồng bộ gửi xuống có mức trần', () {
    Kdf kdf(int m, int t) => Kdf.fromJson({'name': 'argon2id', 'm': m, 't': t, 'p': 1, 'salt': base64.encode(Uint8List(16))});
    expect(() => kdf(262144, 2), throwsFormatException);
    expect(() => kdf(65536, 16), throwsFormatException);
    expect(kdf(65536, 2).memory, 65536);
  });

  group('máy chủ xấu', () {
    test('gửi quá nhiều dữ liệu', () async {
      final c = MockClient.streaming((_, _) async =>
          http.StreamedResponse(Stream.fromIterable(Iterable.generate(100, (_) => Uint8List(1 << 20))), 200));
      await expectLater(send(c, http.Request('GET', Uri.parse('https://a/'))), throwsA(isA<RemoteException>()));
    });
    test('nhỏ giọt mãi không xong', () async {
      var cancelled = false;
      final body = StreamController<List<int>>(onCancel: () => cancelled = true);
      final t = Timer.periodic(const Duration(milliseconds: 20), (_) => body.add([1]));
      final c = MockClient.streaming((_, _) async => http.StreamedResponse(body.stream, 200));
      await expectLater(
          send(c, http.Request('GET', Uri.parse('https://a/')), limit: const Duration(milliseconds: 300)),
          throwsA(isA<RemoteException>()));
      expect(cancelled, isTrue);
      t.cancel();
    });
  });

  test('chỉ máy trong mạng nội bộ mới được dùng HTTP thường', () {
    for (final h in ['localhost', '127.0.0.1', '10.0.0.5', '192.168.1.9', '172.16.0.1', '172.31.9.9', 'nas.local', 'kho.nha.lan', '::1']) {
      expect(isPrivateHost(h), isTrue, reason: h);
    }
    for (final h in ['10.evil.com', 'localhost.evil.com', '127.0.0.1.evil.com', '192.168.1.evil.com', '172.32.0.1', '8.8.8.8', '10.0.0.999', 'evil.com', 'local']) {
      expect(isPrivateHost(h), isFalse, reason: h);
    }
  });

  test('cờ mở bằng khoá của máy nằm cùng tệp kho', () async {
    final key = VaultFile.newKey();
    final f = VaultFile.parse(await VaultFile.encode(key, VaultData(), null, deviceAuth: true));
    expect([f.deviceAuth, f.hasPassword], [true, false]);
    expect(VaultFile.parse(await VaultFile.encode(key, VaultData(), null)).deviceAuth, isFalse);
  });

  test('mã dự phòng: tách từ văn bản dán vào, giữ qua sao lưu, mất khi xoá hẳn', () async {
    final list = RecoveryCode.parse('1. abcd-1234\n2) efgh-5678\n\n- 11112222\nabcd-1234\n  1234 5678  ');
    expect(list.map((r) => r.code), ['abcd-1234', 'efgh-5678', '11112222', '1234 5678']);
    final a = Account(issuer: 'x', name: '', secret: base32Decode('JBSWY3DPEHPK3PXP'),
        recovery: [const RecoveryCode('a', used: true), const RecoveryCode('b')]);
    final (back, _) = await BackupEnvelope.decrypt(await BackupEnvelope.encrypt([a], await DerivedKey.create('p')), 'p');
    expect(back.single.recovery.map((r) => (r.code, r.used)), [('a', true), ('b', false)]);
    expect(a.tombstone().recovery, isEmpty);
  });

  test('soát tài khoản và tìm không dấu', () {
    Account acc(String s, {String issuer = 'x', List<RecoveryCode> recovery = const []}) =>
        Account(issuer: issuer, name: '', secret: base32Decode(s), recovery: recovery);
    final h = AccountHealth.of([
      acc('JBSWY3DP'),
      acc('JBSWY3DPEHPK3PXP', recovery: [const RecoveryCode('a')]),
      acc('JBSWY3DPEHPK3PXP', recovery: [const RecoveryCode('a', used: true)]),
    ]);
    expect(h.weak, hasLength(1));
    expect(h.duplicates.single, hasLength(2));
    expect(h.withoutRecovery, hasLength(2));
    expect(foldText('Cá nhân ĐƯỜNG'), 'ca nhan duong');
  });

  test('tệp SQLite có trang trỏ vòng về nhau: báo hỏng ngay, không treo', () {
    const page = 512;
    final b = Uint8List(page * 21), d = ByteData.sublistView(b);
    d.setUint16(16, page);
    for (var i = 0; i < 21; i++) {
      final at = i * page + (i == 0 ? 100 : 0);
      b[at] = 5;
      d.setUint16(at + 3, 100);
      d.setUint32(at + 8, i + 2);
      // Mọi ô đều trỏ tới cùng một chỗ, nơi ghi số của trang kế tiếp.
      for (var k = 0; k < 100; k++) {
        d.setUint16(at + 12 + k * 2, 400);
      }
      d.setUint32(i * page + 400, i + 2);
    }
    final watch = Stopwatch()..start();
    expect(() => SqliteReader(b).table('accounts'), throwsFormatException);
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });
}
