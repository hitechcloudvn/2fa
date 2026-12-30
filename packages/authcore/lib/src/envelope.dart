import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart' show DartArgon2id;

import 'account.dart';
import 'messages.dart';

/// Sai mật khẩu, hoặc tệp đã bị sửa.
class WrongPasswordException implements Exception {
  @override
  String toString() => tr('Sai mật khẩu hoặc tệp đã bị hỏng', 'Wrong password, or the file is corrupted');
}

/// Tham số Argon2id dùng để suy khoá từ mật khẩu.
class Kdf {
  const Kdf({required this.salt, this.memory = 65536, this.iterations = 2, this.lanes = 1});

  /// 64 MiB, 2 vòng: gấp hơn ba lần mức tối thiểu OWASP khuyến nghị (19 MiB, 2 vòng).
  factory Kdf.fresh() => Kdf(salt: randomBytes(16));

  /// Cho tệp sao lưu và tệp xuất, thứ nằm ngoài máy và có thể bị dò mật khẩu mãi mãi: 64 MiB, 3 vòng, đúng bộ nhớ và số
  /// vòng RFC 9106 khuyên dùng cho máy ít bộ nhớ. Tham số ghi trong tệp và nằm trong giới hạn [Kdf.fromJson] của mọi bản
  /// đã phát hành (131072 KiB, 4 vòng, 4 làn). Chỉ dùng một làn, vì bản 1.5.0 trở về trước có thể sập khi mở tệp nhiều làn,
  /// xem [argon2id]. Mở kho và đồng bộ giữ mức thường vì người dùng phải chờ.
  factory Kdf.strong() => Kdf(salt: randomBytes(16), iterations: 3);

  final Uint8List salt;

  /// Đơn vị KiB.
  final int memory;
  final int iterations, lanes;

  Map<String, Object?> toJson() =>
      {'name': 'argon2id', 'm': memory, 't': iterations, 'p': lanes, 'salt': base64.encode(salt)};

  factory Kdf.fromJson(Map<String, Object?> j) {
    if (j['name'] != 'argon2id') throw FormatException(tr('Không hỗ trợ cách suy khoá {0}', 'Unsupported key derivation {0}', [j['name']]));
    final m = j['m'] as int, t = j['t'] as int, p = j['p'] as int;
    // Chặn tệp cố ý khai báo tham số quá lớn để làm treo máy.
    // Tệp đồng bộ do máy chủ gửi xuống nên mức trần phải vừa sức điện thoại.
    if (m < 8 || m > 131072 || t < 1 || t > 4 || p < 1 || p > 4) {
      throw FormatException(tr('Tham số suy khoá không hợp lệ', 'Invalid key derivation parameters'));
    }
    return Kdf(salt: base64.decode(j['salt'] as String), memory: m, iterations: t, lanes: p);
  }

  Future<Uint8List> derive(String password) => argon2id(utf8.encode(password), salt,
      memory: memory, iterations: iterations, lanes: lanes);
}

/// Chạy ở luồng riêng để giao diện không bị khựng.
///
/// `maxIsolates: 0` là bắt buộc: mặc định thư viện chia việc cho các luồng con qua một vùng nhớ gốc và có lúc giải phóng nó
/// khi luồng con còn đang ghi, làm sập cả ứng dụng (gặp khoảng 1 trong 40 lần với 4 làn). Tự tính trong luồng này còn nhanh hơn.
Future<Uint8List> argon2id(List<int> password, Uint8List salt,
        {required int memory, required int iterations, required int lanes, int length = 32}) =>
    Isolate.run(() async => Uint8List.fromList(await (await DartArgon2id(
                memory: memory, iterations: iterations, parallelism: lanes, hashLength: length, maxIsolates: 0, blocksPerProcessingChunk: -1)
            .deriveKey(secretKey: SecretKey(password), nonce: salt))
        .extractBytes()));

/// Chống máy tính lượng tử: kho, bản sao lưu, tệp đồng bộ và tệp xuất chỉ dùng mật mã đối xứng (Argon2id rồi AES-256-GCM),
/// không có trao đổi khoá hay chữ ký công khai nào để thuật toán Shor phá. Thuật toán Grover giảm độ khó dò khoá 256 bit
/// xuống còn khoảng 2^128 bước nối tiếp, vẫn ngoài tầm. Chỗ yếu nhất luôn là mật khẩu, và Argon2id bắt mỗi lần đoán tốn 64
/// MiB nên máy lượng tử cũng không được lợi. Phần duy nhất có khoá công khai là ghép máy, xem `pairing.dart` và `mlkem.dart`.
final _aes = AesGcm.with256bits();

/// AES-256-GCM. Kết quả gồm nonce (12 byte), bản mã và thẻ xác thực (16 byte).
Future<Uint8List> seal(Uint8List key, List<int> plain, {List<int> aad = const []}) async {
  final box = await _aes.encrypt(plain, secretKey: SecretKey(key), nonce: randomBytes(12), aad: aad);
  return box.concatenation();
}

Future<Uint8List> unseal(Uint8List key, Uint8List sealed, {List<int> aad = const []}) async {
  if (sealed.length < 28) throw FormatException(tr('Dữ liệu mã hoá quá ngắn', 'The encrypted data is too short'));
  return aesGcmOpen(key, sealed.sublist(0, 12), sealed.sublist(12), aad: aad);
}

/// Mở AES-GCM với thẻ xác thực nằm ở cuối [cipherAndTag].
Future<Uint8List> aesGcmOpen(Uint8List key, Uint8List nonce, Uint8List cipherAndTag,
    {List<int> aad = const []}) async {
  if (cipherAndTag.length < 16) throw FormatException(tr('Dữ liệu mã hoá quá ngắn', 'The encrypted data is too short'));
  final n = cipherAndTag.length - 16;
  try {
    return Uint8List.fromList(await _aes.decrypt(
        SecretBox(cipherAndTag.sublist(0, n), nonce: nonce, mac: Mac(cipherAndTag.sublist(n))),
        secretKey: SecretKey(key),
        aad: aad));
  } on SecretBoxAuthenticationError {
    throw WrongPasswordException();
  }
}

/// Khoá đã suy sẵn từ mật khẩu, giữ lại để lần đồng bộ sau không phải chạy lại Argon2.
class DerivedKey {
  DerivedKey(this.password, this.kdf, this.key);
  final String password;
  final Kdf kdf;
  final Uint8List key;

  static Future<DerivedKey> create(String password, [Kdf? kdf]) async {
    kdf ??= Kdf.fresh();
    return DerivedKey(password, kdf, await kdf.derive(password));
  }

  bool matches(String password, Kdf kdf) =>
      this.password == password && jsonEncode(this.kdf.toJson()) == jsonEncode(kdf.toJson());
}

/// Tệp sao lưu `.htc2fa`, cũng là định dạng đồng bộ lên đám mây. Máy chủ chỉ thấy bản mã.
class BackupEnvelope {
  static const format = 'hitechcloud-2fa-backup';
  static const version = 1;

  static List<int> _aad(Kdf kdf) => utf8.encode('$format|$version|${jsonEncode(kdf.toJson())}');

  static Future<Uint8List> encrypt(List<Account> accounts, DerivedKey key) async {
    final plain = utf8.encode(jsonEncode({'accounts': [for (final a in accounts) a.toJson()]}));
    return utf8.encode(jsonEncode({
      'format': format,
      'version': version,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'kdf': key.kdf.toJson(),
      'cipher': 'aes-256-gcm',
      'data': base64.encode(await seal(key.key, plain, aad: _aad(key.kdf))),
    }));
  }

  static bool looksLike(Object? json) => json is Map && json['format'] == format;

  /// Giải mã. Truyền [cached] để dùng lại khoá đã suy nếu còn khớp.
  static Future<(List<Account>, DerivedKey)> decrypt(Uint8List bytes, String password,
      {DerivedKey? cached}) async {
    final j = jsonDecode(utf8.decode(bytes));
    if (!looksLike(j)) throw FormatException(tr('Không phải tệp sao lưu HiTechCloud 2FA', 'Not a HiTechCloud 2FA backup'));
    if (j['version'] != version) {
      throw FormatException(tr('Tệp được tạo bởi phiên bản mới hơn, hãy cập nhật ứng dụng', 'The file was made by a newer version, please update the app'));
    }
    final kdf = Kdf.fromJson((j['kdf'] as Map).cast());
    final key = cached != null && cached.matches(password, kdf)
        ? cached
        : await DerivedKey.create(password, kdf);
    final plain = await unseal(key.key, base64.decode(j['data'] as String), aad: _aad(kdf));
    final body = jsonDecode(utf8.decode(plain)) as Map;
    return (
      [for (final a in body['accounts'] as List) Account.fromJson((a as Map).cast())],
      key
    );
  }
}
