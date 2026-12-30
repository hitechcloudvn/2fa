import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:cryptography/cryptography.dart';
import 'package:pointycastle/export.dart' show Scrypt, ScryptParameters;

import '../base32.dart';
import '../envelope.dart';
import '../messages.dart';
import 'secretstream.dart';

Future<Uint8List> pbkdf2(String password, List<int> salt, int iterations, {bool sha1 = false}) {
  if (iterations < 1 || iterations > 2000000) throw FormatException(tr('Số vòng lặp không hợp lệ', 'Invalid iteration count'));
  return Isolate.run(() async => Uint8List.fromList(await (await Pbkdf2(
              macAlgorithm: sha1 ? Hmac.sha1() : Hmac.sha256(), iterations: iterations, bits: 256)
          .deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt))
      .extractBytes()));
}

/// Chặn tệp cố ý khai báo tham số quá lớn để treo máy. Kiểm tra từng số trước khi nhân, vì tích có
/// thể tràn số. Mức trần vừa đủ cho cấu hình cao nhất mà Ente và Bitwarden cho đặt.
void checkCost({required int mib, required int passes, required int lanes, int maxPasses = 64}) {
  if (mib < 0 || mib > 1024 || passes < 1 || passes > maxPasses || lanes < 1 || lanes > 16 || mib * passes > 10240) {
    throw FormatException(tr('Tệp đòi quá nhiều tài nguyên để mở', 'The file needs too many resources to open'));
  }
}

/// Aegis: scrypt bọc khoá chính, khoá chính mã hoá cơ sở dữ liệu bằng AES-GCM.
Future<Map> openAegis(Map j, String password) async {
  final header = j['header'] as Map;
  final params = header['params'] as Map;
  for (final slot in header['slots'] as List) {
    slot as Map;
    if (slot['type'] != 1) continue; // Loại 1 là mật khẩu, các loại khác gắn với vân tay của máy cũ.
    final n = slot['n'] as int, r = slot['r'] as int, p = slot['p'] as int;
    if (n < 2 || n > 1 << 20 || n & (n - 1) != 0 || r < 1 || r > 32) {
      throw FormatException(tr('Tệp Aegis bị hỏng', 'The Aegis file is corrupted'));
    }
    checkCost(mib: (128 * n * r) >> 20, passes: p, lanes: 1);
    final salt = hexDecode(slot['salt'] as String);
    final key = await Isolate.run(() => (Scrypt()..init(ScryptParameters(n, r, p, 32, salt)))
        .process(utf8.encode(password)));
    final kp = slot['key_params'] as Map;
    try {
      final master = await aesGcmOpen(key, hexDecode(kp['nonce'] as String),
          hexDecode('${slot['key']}${kp['tag']}'));
      final db = await aesGcmOpen(
          master,
          hexDecode(params['nonce'] as String),
          Uint8List.fromList(
              [...base64.decode(j['db'] as String), ...hexDecode(params['tag'] as String)]));
      return jsonDecode(utf8.decode(db)) as Map;
    } on WrongPasswordException {
      continue;
    }
  }
  throw WrongPasswordException();
}

/// 2FAS: "bản mã:muối:nonce", PBKDF2-SHA256 10.000 vòng, AES-GCM.
Future<String> open2fas(String text, String password) async {
  final parts = text.split(':').map(base64.decode).toList();
  if (parts.length < 3) throw FormatException(tr('Tệp 2FAS bị hỏng', 'The 2FAS file is corrupted'));
  final key = await pbkdf2(password, parts[1], 10000);
  return utf8.decode(await aesGcmOpen(key, parts[2], parts[0]));
}

/// andOTP: số vòng (4 byte), muối (12), nonce (12), bản mã. PBKDF2-SHA1, AES-GCM.
bool looksLikeAndOtpEncrypted(Uint8List b) {
  if (b.length < 44) return false;
  final n = ByteData.sublistView(b).getUint32(0);
  return n >= 1000 && n <= 1000000 && b[0] == 0;
}

Future<String> openAndOtp(Uint8List b, String password) async {
  final key = await pbkdf2(password, b.sublist(4, 16), ByteData.sublistView(b).getUint32(0), sha1: true);
  return utf8.decode(await aesGcmOpen(key, b.sublist(16, 28), b.sublist(28)));
}

/// Stratum (tên cũ Authenticator Pro) khi đặt mật khẩu. Đầu tệp là một dòng chữ 16 byte cho biết kiểu mã hoá.
const stratumHeader = 'AUTHENTICATORPRO', _stratumOldHeader = 'AuthenticatorPro';

bool looksLikeStratumEncrypted(Uint8List b) =>
    b.length > 60 && const {stratumHeader, _stratumOldHeader}.contains(String.fromCharCodes(b, 0, 16));

Future<String> openStratum(Uint8List b, String password) async {
  if (String.fromCharCodes(b, 0, 16) == stratumHeader) {
    final key = await stratumKey(password, b.sublist(16, 32));
    return utf8.decode(await aesGcmOpen(key, b.sublist(32, 44), b.sublist(44)));
  }
  // Bản trước 2023: muối 20 byte, IV 16 byte, AES-CBC không có thẻ xác thực nên sai mật khẩu thì ra rác.
  final key = await pbkdf2(password, b.sublist(16, 36), 64000, sha1: true);
  try {
    return utf8.decode(await AesCbc.with256bits(macAlgorithm: MacAlgorithm.empty)
        .decrypt(SecretBox(b.sublist(52), nonce: b.sublist(36, 52), mac: Mac.empty), secretKey: SecretKey(key)));
  } on Object {
    throw WrongPasswordException();
  }
}

Future<Uint8List> stratumKey(String password, Uint8List salt) =>
    argon2id(utf8.encode(password), salt, memory: 65536, iterations: 3, lanes: 4);

/// Ente Auth: Argon2id rồi XChaCha20-Poly1305 dạng luồng của libsodium.
Future<String> openEnte(Map j, String password) async {
  final k = j['kdfParams'] as Map;
  final mem = k['memLimit'] as int, passes = k['opsLimit'] as int;
  if (mem < 8192) throw FormatException(tr('Tệp Ente bị hỏng', 'The Ente file is corrupted'));
  checkCost(mib: mem >> 20, passes: passes, lanes: 1);
  final key = await argon2id(utf8.encode(password), base64.decode(k['salt'] as String),
      memory: mem ~/ 1024, iterations: passes, lanes: 1);
  return utf8.decode(await secretStreamOpen(key, base64.decode(j['encryptionNonce'] as String),
      base64.decode(j['encryptedData'] as String)));
}

List<int> hkdfExpand(List<int> key, String info) => c.Hmac(c.sha256, key).convert([...utf8.encode(info), 1]).bytes;

/// Bitwarden "Password protected": khoá từ PBKDF2 hoặc Argon2id, tách đôi bằng HKDF-Expand,
/// AES-256-CBC kèm HMAC-SHA256.
Future<String> openBitwarden(Map j, String password) async {
  final salt = utf8.encode(j['salt'] as String);
  final Uint8List base;
  if (j['kdfType'] == 1) {
    final mib = j['kdfMemory'] as int, passes = j['kdfIterations'] as int, lanes = j['kdfParallelism'] as int;
    checkCost(mib: mib, passes: passes, lanes: lanes);
    base = await argon2id(utf8.encode(password), Uint8List.fromList(c.sha256.convert(salt).bytes),
        memory: mib * 1024, iterations: passes, lanes: lanes);
  } else {
    base = await pbkdf2(password, salt, j['kdfIterations'] as int);
  }
  List<int> expand(String info) => hkdfExpand(base, info);
  final m = RegExp(r'^2\.([^|]+)\|([^|]+)\|(.+)$').firstMatch(j['data'] as String);
  if (m == null) throw FormatException(tr('Tệp Bitwarden dùng kiểu mã hoá chưa hỗ trợ', 'The Bitwarden file uses an unsupported encryption type'));
  final iv = base64.decode(m[1]!), ct = base64.decode(m[2]!), mac = base64.decode(m[3]!);
  if (!_equal(c.Hmac(c.sha256, expand('mac')).convert([...iv, ...ct]).bytes, mac)) {
    throw WrongPasswordException();
  }
  final plain = await AesCbc.with256bits(macAlgorithm: MacAlgorithm.empty)
      .decrypt(SecretBox(ct, nonce: iv, mac: Mac.empty), secretKey: SecretKey(expand('enc')));
  return utf8.decode(plain);
}

bool _equal(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var d = 0;
  for (var i = 0; i < a.length; i++) {
    d |= a[i] ^ b[i];
  }
  return d == 0;
}
