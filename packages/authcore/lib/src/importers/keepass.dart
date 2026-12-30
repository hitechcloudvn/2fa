import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:pointycastle/export.dart';

import '../account.dart';
import '../base32.dart';
import '../envelope.dart';
import '../messages.dart';
import '../otp.dart';
import 'encrypted.dart';
import 'importer.dart';
import 'json_formats.dart';
import 'zip.dart';

/// KeePass: tệp XML xuất ra, hoặc thẳng cơ sở dữ liệu KDBX 4 của KeePassXC, KeePass 2, KeePassDX, Strongbox.
/// Chỉ lấy phần mã 2FA, tên và tài khoản. Mật khẩu trong tệp không được giữ lại.

bool looksLikeKdbx(Uint8List b) => b.length > 12 && ByteData.sublistView(b).getUint32(0, Endian.little) == 0x9AA2D903;

bool looksLikeKeePassXml(String text) => text.startsWith('<') && text.contains('<KeePassFile');

FormatException _broken() => FormatException(tr('Tệp KeePass bị hỏng', 'The KeePass file is corrupted'));

ImportResult importKeePassXml(String text) => _readEntries(_parseXml(text));

/// Mở KDBX 4 bằng mật khẩu. Định dạng theo https://keepass.info/help/kb/kdbx.html.
Future<ImportResult> openKdbx(Uint8List b, String password) => _guard(() async {
      final data = ByteData.sublistView(b);
      if (data.getUint32(4, Endian.little) != 0xB54BFB67) throw _broken();
      if (data.getUint16(10, Endian.little) != 4) {
        throw FormatException(tr('Tệp KeePass này theo định dạng cũ. Hãy mở bằng KeePassXC, đổi sang KDBX 4 rồi thử lại',
            'This KeePass file uses an old format. Open it in KeePassXC, switch it to KDBX 4 and try again'));
      }
      final head = <int, Uint8List>{};
      var at = 12;
      while (!head.containsKey(0)) {
        final size = data.getUint32(at + 1, Endian.little);
        head[b[at]] = Uint8List.sublistView(b, at + 5, at + 5 + size);
        at += 5 + size;
      }
      final header = Uint8List.sublistView(b, 0, at), seed = head[4]!;
      if (!_same(c.sha256.convert(header).bytes, b.sublist(at, at + 32))) throw _broken();
      final key = await _transform(_dictionary(head[11]!), password);
      final macBase = c.sha512.convert([...seed, ...key, 1]).bytes;
      List<int> mac(Uint8List index, List<int> body) => c.Hmac(c.sha256, c.sha512.convert([...index, ...macBase]).bytes).convert(body).bytes;
      if (!_same(mac(Uint8List(8)..fillRange(0, 8, 0xFF), header), b.sublist(at + 32, at + 64))) throw WrongPasswordException();
      at += 64;
      final sealed = BytesBuilder();
      for (var i = 0;; i++) {
        final size = data.getUint32(at + 32, Endian.little), index = Uint8List(8)..buffer.asByteData().setUint32(0, i, Endian.little);
        final body = Uint8List.sublistView(b, at + 36, at + 36 + size);
        if (!_same(mac(index, [...index, ...b.sublist(at + 32, at + 36), ...body]), b.sublist(at, at + 32))) throw _broken();
        if (size == 0) break;
        sealed.add(body);
        at += 36 + size;
      }
      final master = Uint8List.fromList(c.sha256.convert([...seed, ...key]).bytes), iv = head[7]!;
      var plain = switch (hexEncode(head[2]!)) {
        '31c1f2e6bf714350be5805216afc5aff' => _aesCbc(master, iv, sealed.takeBytes()),
        'd6038a2b8b6f4cb5a524339a31dbb59a' => _chacha(master, iv, sealed.takeBytes()),
        _ => throw FormatException(tr('Tệp KeePass dùng kiểu mã hoá chưa hỗ trợ', 'The KeePass file uses an unsupported encryption type')),
      };
      if (head[3]!.first == 1) plain = inflate(plain, gzip: true);
      // Phần đầu bên trong: kiểu và khoá của lớp che các ô mật khẩu, tệp đính kèm thì bỏ qua.
      final inner = ByteData.sublistView(plain);
      var pos = 0, stream = 0;
      var streamKey = Uint8List(0);
      while (true) {
        final id = plain[pos], size = inner.getUint32(pos + 1, Endian.little);
        final value = Uint8List.sublistView(plain, pos + 5, pos + 5 + size);
        pos += 5 + size;
        if (id == 0) break;
        if (id == 1) stream = ByteData.sublistView(value).getUint32(0, Endian.little);
        if (id == 2) streamKey = value;
      }
      if (stream != 3) throw FormatException(tr('Tệp KeePass dùng kiểu mã hoá chưa hỗ trợ', 'The KeePass file uses an unsupported encryption type'));
      final root = _parseXml(utf8.decode(Uint8List.sublistView(plain, pos))), k = c.sha512.convert(streamKey).bytes;
      _reveal(root, (all) => _chacha(Uint8List.fromList(k.sublist(0, 32)), Uint8List.fromList(k.sublist(32, 44)), all));
      return _readEntries(root);
    });

/// Tệp bị cắt cụt hay sửa bậy thì mọi chỗ đọc quá cuối đều quy về một lỗi dễ hiểu.
Future<T> _guard<T>(Future<T> Function() read) async {
  try {
    return await read();
  } on RangeError {
    throw _broken();
  } on TypeError {
    throw _broken();
  } on ArgumentError {
    throw _broken();
  }
}

bool _same(List<int> a, List<int> b) {
  var d = a.length ^ b.length;
  for (var i = 0; i < a.length && i < b.length; i++) {
    d |= a[i] ^ b[i];
  }
  return d == 0;
}

Map<String, Object> _dictionary(Uint8List b) {
  final d = ByteData.sublistView(b), out = <String, Object>{};
  var at = 2;
  while (b[at] != 0) {
    final type = b[at], nameSize = d.getUint32(at + 1, Endian.little), name = utf8.decode(b.sublist(at + 5, at + 5 + nameSize));
    at += 5 + nameSize;
    final size = d.getUint32(at, Endian.little), value = Uint8List.fromList(b.sublist(at + 4, at + 4 + size));
    // Số 64 bit ở đây là vòng lặp và bộ nhớ; hai nửa lớn bất thường thì bước kiểm tra sau sẽ chặn.
    out[name] = switch (type) {
      0x04 => ByteData.sublistView(value).getUint32(0, Endian.little),
      0x05 => ByteData.sublistView(value).getUint32(0, Endian.little) + ByteData.sublistView(value).getUint32(4, Endian.little) * 0x100000000,
      _ => value,
    };
    at += 4 + size;
  }
  return out;
}

Future<Uint8List> _transform(Map<String, Object> p, String password) {
  // Chỉ mật khẩu. Tệp còn cần tệp khoá hay YubiKey thì sẽ báo sai mật khẩu.
  final composite = Uint8List.fromList(c.sha256.convert(c.sha256.convert(utf8.encode(password)).bytes).bytes);
  final salt = p['S']! as Uint8List, id = hexEncode(p[r'$UUID']! as Uint8List);
  if (id == 'c9d9f39a628a4460bf740d08c18a4fea') {
    final rounds = p['R']! as int;
    if (rounds < 0 || rounds > 50000000) throw FormatException(tr('Tệp đòi quá nhiều tài nguyên để mở', 'The file needs too many resources to open'));
    return Isolate.run(() {
      final aes = AESEngine()..init(true, KeyParameter(salt));
      for (var i = 0; i < rounds; i++) {
        aes
          ..processBlock(composite, 0, composite, 0)
          ..processBlock(composite, 16, composite, 16);
      }
      return Uint8List.fromList(c.sha256.convert(composite).bytes);
    });
  }
  final type = switch (id) {
    'ef636ddf8c29444b91f7a9a403e30a0c' => Argon2Parameters.ARGON2_d,
    '9e298b1956db4773b23dfc3ec6f0a1e6' => Argon2Parameters.ARGON2_id,
    _ => throw _broken(),
  };
  final memory = p['M']! as int, passes = p['I']! as int, lanes = p['P']! as int, version = p['V'] as int? ?? 0x13;
  // KeePassXC tự chỉnh cho máy tính mất một giây nên hay có rất nhiều vòng trên ít bộ nhớ.
  checkCost(mib: memory >> 20, passes: passes, lanes: lanes, maxPasses: 2000);
  if (memory < 8192 * lanes) throw _broken();
  return Isolate.run(() => (Argon2BytesGenerator()
        ..init(Argon2Parameters(type, salt,
            desiredKeyLength: 32, iterations: passes, memory: memory ~/ 1024, lanes: lanes, version: version)))
      .process(composite));
}

Uint8List _aesCbc(Uint8List key, Uint8List iv, Uint8List data) =>
    (PaddedBlockCipherImpl(PKCS7Padding(), CBCBlockCipher(AESEngine()))
          ..init(false, PaddedBlockCipherParameters(ParametersWithIV(KeyParameter(key), iv), null)))
        .process(data);

Uint8List _chacha(Uint8List key, Uint8List iv, Uint8List data) =>
    (ChaCha7539Engine()..init(false, ParametersWithIV(KeyParameter(key), iv))).process(data);

/// Lớp che là một dòng khoá liền mạch chạy qua mọi ô được che theo thứ tự trong tệp, kể cả ô không dùng tới.
void _reveal(_Node root, Uint8List Function(Uint8List) open) {
  final nodes = [for (final n in root.all) if (n.name == 'Value' && n.attributes.contains('Protected="True"')) n];
  final parts = [for (final n in nodes) base64.decode(n.text.trim())];
  final plain = open(Uint8List.fromList([for (final p in parts) ...p]));
  var at = 0;
  for (final (i, n) in nodes.indexed) {
    n.text = utf8.decode(plain.sublist(at, at += parts[i].length), allowMalformed: true);
  }
}

ImportResult _readEntries(_Node root) {
  final out = ImportCollector(), file = root.child('KeePassFile') ?? (throw _broken());
  final meta = file.child('Meta'), top = file.child('Root')?.child('Group');
  final bin = meta?.child('RecycleBinEnabled')?.text == 'False' ? null : meta?.child('RecycleBinUUID')?.text;
  void walk(_Node group, String? tag) {
    for (final e in group.children) {
      if (e.name == 'Group' && (bin == null || e.child('UUID')?.text != bin)) walk(e, e.child('Name')?.text.trim());
      if (e.name != 'Entry') continue;
      final f = {
        for (final s in e.children)
          if (s.name == 'String') s.child('Key')?.text ?? '': s.child('Value')?.text.trim() ?? '',
      };
      out.add(f['Title'] ?? '', () => _account(f, [if (tag != null && tag.isNotEmpty) tag]));
    }
  }

  if (top == null) throw _broken();
  walk(top, null);
  return out.finish('KeePass');
}

/// KeePass lưu mã 2FA theo bốn kiểu, tuỳ ứng dụng và phần bổ trợ. Null khi mục không có mã.
Account? _account(Map<String, String> f, List<String> tags) {
  final title = f['Title'] ?? '', user = f['UserName'] ?? '';
  Account make(Uint8List secret, {OtpType type = OtpType.totp, String? algorithm, String? digits, String? period, String? counter}) => Account(
      issuer: title,
      name: user,
      secret: secret,
      type: type,
      algorithm: OtpAlgorithm.tryParse(algorithm ?? 'SHA1') ??
          (throw FormatException(tr('Thuật toán không được hỗ trợ: {0}', 'Unsupported algorithm: {0}', [algorithm]))),
      digits: checkDigits(int.parse(digits ?? '6')),
      period: checkPeriod(int.parse(period ?? '30')),
      counter: int.parse(counter ?? '0'),
      tags: tags);
  Uint8List? secretOf(String prefix) => switch (f) {
        _ when f['$prefix-Secret-Base32'] != null => base32Decode(f['$prefix-Secret-Base32']!),
        _ when f['$prefix-Secret-Hex'] != null => hexDecode(f['$prefix-Secret-Hex']!),
        _ when f['$prefix-Secret-Base64'] != null => base64.decode(f['$prefix-Secret-Base64']!),
        _ when f['$prefix-Secret'] != null => utf8.encode(f['$prefix-Secret']!),
        _ => null,
      };

  final otp = f['otp'] ?? '';
  if (otp.contains('://')) return accountFromTotpField(otp, issuer: title, name: user).copyWith(tags: tags);
  // Phần bổ trợ KeeOtp: key=...&size=6&step=30&otpHashMode=SHA256.
  if (otp.contains('key=')) {
    final q = Uri.splitQueryString(otp);
    return make(base32Decode(q['key'] ?? ''),
        type: q['type']?.toLowerCase() == 'hotp' ? OtpType.hotp : OtpType.totp,
        algorithm: q['otpHashMode'], digits: q['size'], period: q['step'], counter: q['counter']);
  }
  // KeePassXC đời cũ và phần bổ trợ TrayTOTP: "30;6", hoặc "30;S" với Steam.
  if (f['TOTP Seed'] case final seed? when seed.isNotEmpty) {
    final [step, ...rest] = (f['TOTP Settings'] ?? '30;6').split(';');
    final size = rest.firstOrNull ?? '6';
    return size == 'S' ? make(base32Decode(seed), type: OtpType.steam) : make(base32Decode(seed), digits: size, period: step);
  }
  // Kiểu có sẵn của KeePass từ bản 2.47.
  if (secretOf('TimeOtp') case final secret?) {
    return make(secret, algorithm: f['TimeOtp-Algorithm'], digits: f['TimeOtp-Length'], period: f['TimeOtp-Period']);
  }
  if (secretOf('HmacOtp') case final secret?) return make(secret, type: OtpType.hotp, counter: f['HmacOtp-Counter']);
  return null;
}

class _Node {
  _Node(this.name, [this.attributes = '']);
  final String name, attributes;
  final children = <_Node>[];
  String text = '';

  _Node? child(String name) => children.where((n) => n.name == name).firstOrNull;
  Iterable<_Node> get all sync* {
    // Không đệ quy: tệp cố ý lồng sâu sẽ làm tràn ngăn xếp.
    final stack = [this];
    while (stack.isNotEmpty) {
      final n = stack.removeLast();
      yield n;
      stack.addAll(n.children.reversed);
    }
  }
}

/// Bộ đọc XML tối giản cho đúng tệp KeePass: thẻ, chữ, CDATA và năm ký hiệu chuẩn. Không đọc DTD nên không dính các kiểu
/// tấn công bằng thực thể ngoài.
_Node _parseXml(String s) {
  final root = _Node(''), stack = [root], text = StringBuffer();
  final tag = RegExp(r'<!--.*?-->|<\?.*?\?>|<!\[CDATA\[(.*?)\]\]>|<(/?)([A-Za-z_][\w.:-]*)([^>]*?)(/?)>', dotAll: true);
  var at = 0;
  for (final m in tag.allMatches(s)) {
    text.write(_unescape(s.substring(at, m.start)));
    at = m.end;
    if (m[1] != null) text.write(m[1]);
    final name = m[3];
    if (name == null) continue;
    if (m[2] == '/') {
      if (stack.length < 2 || stack.last.name != name) throw _broken();
      final n = stack.removeLast();
      if (n.children.isEmpty) n.text = text.toString();
    } else {
      final n = _Node(name, m[4]!);
      stack.last.children.add(n);
      if (m[5] != '/') stack.add(n);
      if (stack.length > 100) throw _broken();
    }
    text.clear();
  }
  if (stack.length != 1) throw _broken();
  return root;
}

String _unescape(String s) => !s.contains('&')
    ? s
    : s.replaceAllMapped(RegExp('&(#x?)?([0-9A-Za-z]+);'), (m) {
        if (m[1] != null) {
          final code = int.tryParse(m[2]!, radix: m[1] == '#x' ? 16 : 10);
          return code == null || code > 0x10FFFF ? '' : String.fromCharCode(code);
        }
        return const {'lt': '<', 'gt': '>', 'amp': '&', 'quot': '"', 'apos': "'"}[m[2]] ?? '';
      });
