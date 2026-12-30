import 'dart:typed_data';

import 'messages.dart';

const _alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

/// Giải mã Base32 (RFC 4648). Bỏ qua khoảng trắng, dấu gạch và dấu `=`,
/// vì nhiều dịch vụ in khoá theo nhóm bốn ký tự.
Uint8List base32Decode(String input) {
  final text = input.toUpperCase().replaceAll(RegExp(r'[\s\-=]'), '');
  final out = BytesBuilder();
  var buffer = 0, bits = 0;
  for (var i = 0; i < text.length; i++) {
    final v = _alphabet.indexOf(text[i]);
    if (v < 0) throw FormatException(tr('Khoá Base32 có ký tự không hợp lệ', 'The Base32 key contains an invalid character'), input, i);
    buffer = ((buffer << 5) | v) & 0xFFFF;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      out.addByte((buffer >> bits) & 0xFF);
    }
  }
  return out.toBytes();
}

/// Mã hoá Base32, không có dấu `=` ở cuối.
String base32Encode(List<int> bytes) {
  final out = StringBuffer();
  var buffer = 0, bits = 0;
  for (final b in bytes) {
    buffer = ((buffer << 8) | b) & 0xFFFF;
    bits += 8;
    while (bits >= 5) {
      bits -= 5;
      out.write(_alphabet[(buffer >> bits) & 31]);
    }
  }
  if (bits > 0) out.write(_alphabet[(buffer << (5 - bits)) & 31]);
  return out.toString();
}

Uint8List hexDecode(String hex) {
  // int.parse nhận cả "-1" và "+a" nên phải soát chữ trước.
  if (!RegExp(r'^([0-9a-fA-F]{2})*$').hasMatch(hex)) throw FormatException(tr('Khoá hex không hợp lệ', 'Invalid hex key'));
  return Uint8List.fromList([
    for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16),
  ]);
}

String hexEncode(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
