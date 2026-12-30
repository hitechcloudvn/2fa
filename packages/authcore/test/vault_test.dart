import 'dart:convert';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:test/test.dart';

Account acc(String id, {int t = 1, String name = 'n', int? deleted, OtpType type = OtpType.totp, int counter = 0}) => Account(
    id: id, issuer: 'I', name: name, secret: Uint8List.fromList([1, 2, 3]), updatedAt: t, deletedAt: deleted, type: type, counter: counter);

/// Kho lưu trong bộ nhớ, có kiểm tra ghi xen như máy chủ thật.
class MemoryStore implements RemoteStore {
  Uint8List? bytes;
  int rev = 0, writes = 0;
  void Function()? beforeWrite;

  @override
  Future<RemoteBlob?> read() async => bytes == null ? null : RemoteBlob(bytes!, revision: '$rev');

  @override
  Future<void> write(Uint8List b, {RemoteBlob? previous}) async {
    final hook = beforeWrite;
    beforeWrite = null;
    hook?.call();
    if ((previous?.revision ?? '0') != '$rev') throw RemoteConflict();
    bytes = b;
    rev++;
    writes++;
  }
}

void main() {
  test('sao lưu: mã hoá, giải mã, sai mật khẩu, sửa đổi', () async {
    final file = await BackupEnvelope.encrypt([acc('a', name: 'bí mật')], await DerivedKey.create('đúng'));
    expect(utf8.decode(file), isNot(contains('bí mật')));
    final (list, _) = await BackupEnvelope.decrypt(file, 'đúng');
    expect(list.single.name, 'bí mật');
    await expectLater(BackupEnvelope.decrypt(file, 'sai'), throwsA(isA<WrongPasswordException>()));
    final j = jsonDecode(utf8.decode(file)) as Map;
    final data = base64.decode(j['data'] as String);
    data[20] ^= 1;
    j['data'] = base64.encode(data);
    await expectLater(BackupEnvelope.decrypt(utf8.encode(jsonEncode(j)), 'đúng'), throwsA(isA<WrongPasswordException>()));
    (j['kdf'] as Map)['m'] = 99999999;
    await expectLater(BackupEnvelope.decrypt(utf8.encode(jsonEncode(j)), 'đúng'), throwsFormatException);
  });

  test('kho trên máy: mở bằng khoá hoặc mật khẩu', () async {
    final key = VaultFile.newKey();
    final data = VaultData(accounts: [acc('a').copyWith(usageCount: 3)], local: {'sync': 'tuyệt mật'});
    final bytes = await VaultFile.encode(key, data, await VaultFile.wrapKey(key, 'pw1234'));
    expect(utf8.decode(bytes), isNot(contains('tuyệt mật')));
    final f = VaultFile.parse(bytes);
    expect(f.hasPassword, isTrue);
    await expectLater(f.unlockWithPassword('khác'), throwsA(isA<WrongPasswordException>()));
    final opened = await f.open(await f.unlockWithPassword('pw1234'));
    expect(opened.accounts.single.usageCount, 3);
    expect(opened.local['sync'], 'tuyệt mật');
    expect(VaultFile.parse(await VaultFile.encode(key, data, null)).hasPassword, isFalse);
  });

  group('gộp', () {
    test('bản mới hơn thắng, không phụ thuộc thứ tự', () {
      final a = [acc('1', t: 5, name: 'mới'), acc('2')], b = [acc('1', t: 3, name: 'cũ'), acc('3')];
      final x = mergeAccounts(a, b), y = mergeAccounts(b, a);
      expect(sameAccounts(x, y), isTrue);
      expect(x, hasLength(3));
      expect(x.firstWhere((e) => e.id == '1').name, 'mới');
    });
    test('cùng mốc giờ vẫn hội tụ', () {
      final a = [acc('1', name: 'x')], b = [acc('1', name: 'y')];
      expect(sameAccounts(mergeAccounts(a, b), mergeAccounts(b, a)), isTrue);
    });
    test('bộ đếm HOTP không bao giờ lùi', () {
      final a = [acc('1', t: 9, type: OtpType.hotp, counter: 2)], b = [acc('1', t: 1, type: OtpType.hotp, counter: 8)];
      expect(mergeAccounts(a, b).single.counter, 8);
    });
    test('xoá lan sang máy khác, khôi phục sau đó thắng', () {
      final now = DateTime.now();
      final old = now.subtract(const Duration(days: 40)).millisecondsSinceEpoch;
      final purged = purgeExpired([acc('1', t: old, deleted: old)], now);
      expect([purged.single.purged, purged.single.secret, purged.single.name], [true, isEmpty, '']);
      expect(mergeAccounts([acc('1', t: old, deleted: old)], purged).single.purged, isTrue);
      expect(mergeAccounts(purged, [acc('1', t: old + 1)]).single.isActive, isTrue);
    });
    test('thùng rác dưới 30 ngày được giữ', () {
      final d = DateTime.now().subtract(const Duration(days: 29)).millisecondsSinceEpoch;
      expect(purgeExpired([acc('1', deleted: d)], DateTime.now()).single.inTrash, isTrue);
    });
  });

  group('đồng bộ', () {
    test('hai máy hội tụ và không ghi thừa', () async {
      final s = MemoryStore();
      final r1 = await syncOnce(store: s, local: [acc('1')], password: 'p');
      expect([r1.pushed, r1.pulled], [true, false]);
      final r2 = await syncOnce(store: s, local: [acc('2')], password: 'p');
      expect([r2.pushed, r2.pulled], [true, true]);
      final r3 = await syncOnce(store: s, local: r1.accounts, password: 'p', cached: r1.key);
      expect([r3.pushed, r3.pulled], [false, true]);
      expect(sameAccounts(r2.accounts, r3.accounts), isTrue);
      expect(s.writes, 2);
      expect(identical(r3.key, r1.key), isTrue, reason: 'dùng lại khoá đã suy');
    });
    test('máy khác ghi xen thì đọc lại và gộp', () async {
      final s = MemoryStore();
      final other = await BackupEnvelope.encrypt([acc('kia')], await DerivedKey.create('p'));
      s.beforeWrite = () {
        s.bytes = other;
        s.rev++;
      };
      final r = await syncOnce(store: s, local: [acc('đây')], password: 'p');
      expect(r.accounts.map((a) => a.id).toSet(), {'kia', 'đây'});
    });
    test('đổi mật khẩu thì mã hoá lại bản trên mây', () async {
      final s = MemoryStore();
      await syncOnce(store: s, local: [acc('1')], password: 'cũ');
      await syncOnce(store: s, local: [acc('1')], password: 'cũ', newPassword: 'mới');
      final (list, _) = await BackupEnvelope.decrypt(s.bytes!, 'mới');
      expect(list, hasLength(1));
      await expectLater(BackupEnvelope.decrypt(s.bytes!, 'cũ'), throwsA(isA<WrongPasswordException>()));
    });
    test('sai mật khẩu thì không ghi đè dữ liệu trên mây', () async {
      final s = MemoryStore();
      await syncOnce(store: s, local: [acc('1')], password: 'p');
      final before = s.bytes;
      await expectLater(syncOnce(store: s, local: [acc('2')], password: 'khác'), throwsA(isA<WrongPasswordException>()));
      expect(s.bytes, before);
    });
  });
}
