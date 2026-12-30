import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:test/test.dart';

void main() {
  // Trích từ ACVP-Server của NIST, phần ML-KEM-keyGen-FIPS203 và ML-KEM-encapDecap-FIPS203.
  final v = jsonDecode(File('test/fixtures/ml-kem-768-acvp.json').readAsStringSync()) as Map;
  Iterable<Map<Object?, Object?>> cases(String k) => (v[k] as List).cast();
  Uint8List hex(Object? s) => hexDecode((s! as String).toLowerCase());

  test('ML-KEM-768 khớp bộ dữ liệu của NIST', () {
    for (final c in cases('keyGen')) {
      final (ek, dk) = MlKem768.keyPairFrom(hex(c['d']), hex(c['z']));
      expect(ek, hex(c['ek']));
      expect(dk, hex(c['dk']));
    }
    for (final c in cases('encapsulation')) {
      final (k, cipher) = MlKem768.encapsulate(hex(c['ek']), message: hex(c['m']));
      expect(cipher, hex(c['c']));
      expect(k, hex(c['k']));
    }
    // Có cả bản mã bị sửa: phải ra đúng khoá giả mà chuẩn quy định.
    for (final c in cases('decapsulation')) {
      expect(MlKem768.decapsulate(hex(c['dk']), hex(c['c'])), hex(c['k']));
    }
    for (final c in cases('encapsulationKeyCheck')) {
      expect(MlKem768.isValidPublic(hex(c['ek'])), c['testPassed']);
    }
  });

  test('hai bên ra cùng khoá, bản mã bị sửa thì không', () {
    for (var i = 0; i < 20; i++) {
      final (ek, dk) = MlKem768.newKeyPair();
      final (k, c) = MlKem768.encapsulate(ek);
      expect(MlKem768.decapsulate(dk, c), k);
      c[i * 50] ^= 1;
      expect(MlKem768.decapsulate(dk, c), isNot(k));
    }
    expect(() => MlKem768.encapsulate(Uint8List(1184)..fillRange(0, 1184, 255)), throwsFormatException);
    expect(() => MlKem768.encapsulate(Uint8List(100)), throwsFormatException);
  });
}
