import 'dart:typed_data';

import 'package:pointycastle/digests/sha3.dart';
import 'package:pointycastle/digests/shake.dart';

import 'account.dart' show randomBytes;

/// ML-KEM-768 theo FIPS 203: cách trao khoá chống được máy tính lượng tử.
///
/// Viết riêng vì Dart chưa có thư viện nào được kiểm định, và chỉ dùng CÙNG với X25519 (xem pairing.dart):
/// nếu phần này có lỗi thì mức an toàn vẫn không thấp hơn X25519. Đối chiếu với bộ dữ liệu kiểm thử ACVP của
/// NIST ở test/mlkem_test.dart. Khoá dùng một lần rồi bỏ, nên không cố chống đo thời gian chạy.
abstract final class MlKem768 {
  static const publicLength = 1184, secretLength = 2400, cipherLength = 1088;

  static const _k = 3, _n = 256, _q = 3329, _du = 10, _dv = 4;

  static (Uint8List public, Uint8List secret) newKeyPair() => keyPairFrom(randomBytes(32), randomBytes(32));

  /// Thuật toán 16. [d] và [z] ngẫu nhiên, mỗi thứ 32 byte.
  static (Uint8List public, Uint8List secret) keyPairFrom(Uint8List d, Uint8List z) {
    final g = _hash(512, [d, [_k]]), rho = g.sublist(0, 32), sigma = g.sublist(32);
    final a = _matrix(rho);
    final s = [for (var i = 0; i < _k; i++) _ntt(_noise(sigma, i))];
    final e = [for (var i = 0; i < _k; i++) _ntt(_noise(sigma, _k + i))];
    final public = BytesBuilder();
    for (var i = 0; i < _k; i++) {
      final t = Int32List.fromList(e[i]);
      for (var j = 0; j < _k; j++) {
        _addProduct(t, a[i][j], s[j]);
      }
      public.add(_pack(t, 12));
    }
    public.add(rho);
    final ek = public.takeBytes();
    final dk = BytesBuilder();
    for (final p in s) {
      dk.add(_pack(p, 12));
    }
    dk
      ..add(ek)
      ..add(_hash(256, [ek]))
      ..add(z);
    return (ek, dk.takeBytes());
  }

  /// Thuật toán 20: tạo khoá chung và bản mã cho người giữ [public]. Ném [FormatException] nếu khoá sai dạng.
  static (Uint8List shared, Uint8List cipher) encapsulate(Uint8List public, {Uint8List? message}) {
    if (!isValidPublic(public)) throw const FormatException('ML-KEM');
    final m = message ?? randomBytes(32), g = _hash(512, [m, _hash(256, [public])]);
    return (g.sublist(0, 32), _encrypt(public, m, g.sublist(32)));
  }

  /// Thuật toán 21. Bản mã sai thì trả về một khoá ngẫu nhiên giả, không báo lỗi, đúng như chuẩn quy định.
  static Uint8List decapsulate(Uint8List secret, Uint8List cipher) {
    if (secret.length != secretLength || cipher.length != cipherLength) throw const FormatException('ML-KEM');
    const s = 384 * _k;
    final ek = secret.sublist(s, s + publicLength), h = secret.sublist(s + publicLength, s + publicLength + 32), z = secret.sublist(secretLength - 32);
    final m = _decrypt(secret, cipher), g = _hash(512, [m, h]);
    final again = _encrypt(ek, m, g.sublist(32)), fake = _shake(256, [z, cipher], 32);
    var diff = 0;
    for (var i = 0; i < cipherLength; i++) {
      diff |= cipher[i] ^ again[i];
    }
    return diff == 0 ? g.sublist(0, 32) : fake;
  }

  /// Đúng độ dài và mọi hệ số đều nhỏ hơn q.
  static bool isValidPublic(Uint8List public) {
    if (public.length != publicLength) return false;
    for (var i = 0; i < 384 * _k; i += 3) {
      final a = public[i] | (public[i + 1] & 15) << 8, b = public[i + 1] >> 4 | public[i + 2] << 4;
      if (a >= _q || b >= _q) return false;
    }
    return true;
  }

  static Uint8List _encrypt(Uint8List ek, Uint8List m, Uint8List r) {
    final a = _matrix(ek.sublist(384 * _k));
    final t = [for (var i = 0; i < _k; i++) _unpack(ek, 384 * i, 12)];
    final y = [for (var i = 0; i < _k; i++) _ntt(_noise(r, i))];
    final out = BytesBuilder();
    for (var i = 0; i < _k; i++) {
      final u = Int32List(_n);
      for (var j = 0; j < _k; j++) {
        _addProduct(u, a[j][i], y[j]);
      }
      _inverse(u);
      final e = _noise(r, _k + i);
      for (var x = 0; x < _n; x++) {
        u[x] = _compress((u[x] + e[x]) % _q, _du);
      }
      out.add(_pack(u, _du));
    }
    final v = Int32List(_n);
    for (var i = 0; i < _k; i++) {
      _addProduct(v, t[i], y[i]);
    }
    _inverse(v);
    final e = _noise(r, 2 * _k);
    for (var x = 0; x < _n; x++) {
      final bit = m[x >> 3] >> (x & 7) & 1;
      v[x] = _compress((v[x] + e[x] + bit * ((_q + 1) ~/ 2)) % _q, _dv);
    }
    out.add(_pack(v, _dv));
    return out.takeBytes();
  }

  static Uint8List _decrypt(Uint8List dk, Uint8List c) {
    final w = Int32List(_n);
    for (var i = 0; i < _k; i++) {
      final u = _unpack(c, 32 * _du * i, _du);
      for (var x = 0; x < _n; x++) {
        u[x] = _expand(u[x], _du);
      }
      _addProduct(w, _unpack(dk, 384 * i, 12), _ntt(u));
    }
    _inverse(w);
    final v = _unpack(c, 32 * _du * _k, _dv), m = Uint8List(32);
    for (var x = 0; x < _n; x++) {
      m[x >> 3] |= _compress((_expand(v[x], _dv) - w[x] + _q) % _q, 1) << (x & 7);
    }
    return m;
  }

  static int _compress(int x, int d) => (((x << d) + _q ~/ 2) ~/ _q) & ((1 << d) - 1);
  static int _expand(int y, int d) => (y * _q + (1 << (d - 1))) >> d;

  static List<List<Int32List>> _matrix(Uint8List rho) =>
      [for (var i = 0; i < _k; i++) [for (var j = 0; j < _k; j++) _uniform(rho, j, i)]];

  /// Thuật toán 7: đa thức ngẫu nhiên đều, dạng NTT.
  static Int32List _uniform(Uint8List rho, int j, int i) {
    final xof = SHAKEDigest(128)..update(Uint8List.fromList([...rho, j, i]), 0, 34);
    final out = Int32List(_n), block = Uint8List(168);
    var n = 0;
    while (n < _n) {
      xof.doOutput(block, 0, block.length);
      for (var p = 0; p < block.length && n < _n; p += 3) {
        final a = block[p] | (block[p + 1] & 15) << 8, b = block[p + 1] >> 4 | block[p + 2] << 4;
        if (a < _q) out[n++] = a;
        if (b < _q && n < _n) out[n++] = b;
      }
    }
    return out;
  }

  /// Thuật toán 8 với eta = 2: đa thức nhiễu nhỏ.
  static Int32List _noise(Uint8List seed, int index) {
    final b = _shake(256, [seed, [index]], 128), out = Int32List(_n);
    for (var i = 0; i < _n; i++) {
      final x = b[i >> 1] >> (4 * (i & 1));
      out[i] = ((x & 1) + (x >> 1 & 1) - (x >> 2 & 1) - (x >> 3 & 1) + _q) % _q;
    }
    return out;
  }

  // 17 là căn nguyên thuỷ bậc 256 của đơn vị theo mô-đun q.
  static int _reversed7(int i) {
    var r = 0;
    for (var b = 0; b < 7; b++) {
      r |= (i >> b & 1) << (6 - b);
    }
    return r;
  }

  static final _zetas = [for (var i = 0; i < 128; i++) 17.modPow(_reversed7(i), _q)];
  static final _gammas = [for (var i = 0; i < 128; i++) 17.modPow(2 * _reversed7(i) + 1, _q)];

  static Int32List _ntt(Int32List f) {
    var i = 1;
    for (var len = 128; len >= 2; len >>= 1) {
      for (var start = 0; start < _n; start += 2 * len) {
        final z = _zetas[i++];
        for (var j = start; j < start + len; j++) {
          final t = z * f[j + len] % _q;
          f[j + len] = (f[j] - t + _q) % _q;
          f[j] = (f[j] + t) % _q;
        }
      }
    }
    return f;
  }

  static void _inverse(Int32List f) {
    var i = 127;
    for (var len = 2; len <= 128; len <<= 1) {
      for (var start = 0; start < _n; start += 2 * len) {
        final z = _zetas[i--];
        for (var j = start; j < start + len; j++) {
          final t = f[j];
          f[j] = (t + f[j + len]) % _q;
          f[j + len] = z * (f[j + len] - t + _q) % _q;
        }
      }
    }
    // 3303 là nghịch đảo của 128.
    for (var j = 0; j < _n; j++) {
      f[j] = f[j] * 3303 % _q;
    }
  }

  /// Cộng tích của [a] và [b] vào [sum], cả ba ở dạng NTT.
  static void _addProduct(Int32List sum, Int32List a, Int32List b) {
    for (var i = 0; i < 128; i++) {
      final x = 2 * i, a0 = a[x], a1 = a[x + 1], b0 = b[x], b1 = b[x + 1];
      sum[x] = (sum[x] + a0 * b0 + a1 * b1 % _q * _gammas[i]) % _q;
      sum[x + 1] = (sum[x + 1] + a0 * b1 + a1 * b0) % _q;
    }
  }

  static Uint8List _pack(Int32List f, int d) {
    final out = Uint8List(32 * d);
    var bits = 0, held = 0, p = 0;
    for (final x in f) {
      bits |= x << held;
      held += d;
      while (held >= 8) {
        out[p++] = bits & 255;
        bits >>= 8;
        held -= 8;
      }
    }
    return out;
  }

  static Int32List _unpack(Uint8List b, int from, int d) {
    final out = Int32List(_n);
    var bits = 0, held = 0, p = from;
    for (var i = 0; i < _n; i++) {
      while (held < d) {
        bits |= b[p++] << held;
        held += 8;
      }
      out[i] = bits & ((1 << d) - 1);
      bits >>= d;
      held -= d;
    }
    return out;
  }

  static Uint8List _hash(int bits, List<List<int>> parts) => SHA3Digest(bits).process(Uint8List.fromList([for (final p in parts) ...p]));

  static Uint8List _shake(int bits, List<List<int>> parts, int length) {
    final input = Uint8List.fromList([for (final p in parts) ...p]), out = Uint8List(length);
    SHAKEDigest(bits)
      ..update(input, 0, input.length)
      ..doFinalRange(out, 0, length);
    return out;
  }
}
