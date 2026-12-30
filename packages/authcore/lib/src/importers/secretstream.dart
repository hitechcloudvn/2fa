import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../envelope.dart';
import '../messages.dart';

int _rotl(int v, int n) => ((v << n) & 0xFFFFFFFF) | (v >> (32 - n));

/// 20 vòng ChaCha trên trạng thái 16 từ. [add] = false cho ra trạng thái thô mà HChaCha20 cần.
Uint32List _chacha(Uint32List input, {bool add = true}) {
  final x = Uint32List.fromList(input);
  void q(int a, int b, int c, int d) {
    x[a] += x[b];
    x[d] = _rotl(x[d] ^ x[a], 16);
    x[c] += x[d];
    x[b] = _rotl(x[b] ^ x[c], 12);
    x[a] += x[b];
    x[d] = _rotl(x[d] ^ x[a], 8);
    x[c] += x[d];
    x[b] = _rotl(x[b] ^ x[c], 7);
  }

  for (var i = 0; i < 10; i++) {
    q(0, 4, 8, 12);
    q(1, 5, 9, 13);
    q(2, 6, 10, 14);
    q(3, 7, 11, 15);
    q(0, 5, 10, 15);
    q(1, 6, 11, 12);
    q(2, 7, 8, 13);
    q(3, 4, 9, 14);
  }
  if (add) {
    for (var i = 0; i < 16; i++) {
      x[i] += input[i];
    }
  }
  return x;
}

Uint32List _words(List<int> bytes) {
  final d = ByteData.sublistView(Uint8List.fromList(bytes));
  return Uint32List.fromList(
      [for (var i = 0; i < bytes.length; i += 4) d.getUint32(i, Endian.little)]);
}

Uint8List _bytes(Iterable<int> words) {
  final list = words.toList();
  final d = ByteData(list.length * 4);
  for (var i = 0; i < list.length; i++) {
    d.setUint32(i * 4, list[i], Endian.little);
  }
  return d.buffer.asUint8List();
}

const _sigma = [0x61707865, 0x3320646e, 0x79622d32, 0x6b206574];

/// Mở một khối `crypto_secretstream_xchacha20poly1305` của libsodium.
Future<Uint8List> secretStreamOpen(Uint8List key, Uint8List header, Uint8List input) async {
  if (header.length != 24 || input.length < 17) throw FormatException(tr('Dữ liệu mã hoá quá ngắn', 'The encrypted data is too short'));
  final h = _chacha(Uint32List.fromList([..._sigma, ..._words(key), ..._words(header.sublist(0, 16))]),
      add: false);
  final sub = [...h.sublist(0, 4), ...h.sublist(12, 16)];
  final nonce = [1, ..._words(header.sublist(16))];
  Uint8List block(int counter) =>
      _bytes(_chacha(Uint32List.fromList([..._sigma, ...sub, counter, ...nonce])));

  final n = input.length - 17;
  final cipher = Uint8List.sublistView(input, 1, 1 + n);
  final first = block(1);
  final tagBlock = Uint8List.fromList(first)..[0] = input[0];
  final lengths = ByteData(16)..setUint32(8, 64 + n, Endian.little);
  final mac = await Poly1305().calculateMac([
    ...tagBlock,
    ...cipher,
    ...Uint8List((16 - 64 + n) & 15),
    ...lengths.buffer.asUint8List(),
  ], secretKey: SecretKey(block(0).sublist(0, 32)));
  if (mac != Mac(input.sublist(1 + n))) throw WrongPasswordException();

  final out = Uint8List(n);
  for (var i = 0; i < n; i += 64) {
    final ks = block(2 + i ~/ 64);
    for (var k = 0; k < 64 && i + k < n; k++) {
      out[i + k] = cipher[i + k] ^ ks[k];
    }
  }
  return out;
}
