import 'dart:convert';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:image/image.dart' as img;
import 'package:qr/qr.dart';

/// Trang HTML để in ra giấy: mỗi tài khoản một mã QR, khoá và mã dự phòng còn dùng được. Tự đủ, không
/// tải gì từ mạng. KHÔNG mã hoá.
String buildPrintSheet(List<Account> accounts, {required String title, required String warning, required String recovery}) {
  final e = const HtmlEscape().convert;
  final out = StringBuffer('''<!DOCTYPE html>
<html><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
<meta name="viewport" content="width=device-width"><title>${e(title)}</title><style>
body{font:14px/1.45 system-ui,sans-serif;color:#131a26;max-width:900px;margin:24px auto;padding:0 16px}
h1{font-size:20px;margin:0 0 4px}.w{color:#b3261e;margin:0 0 20px}
.g{display:grid;grid-template-columns:1fr 1fr;gap:14px}
.c{border:1px solid #d5dbe5;border-radius:12px;padding:12px;display:flex;gap:12px;break-inside:avoid}
svg{width:118px;height:118px;flex:none}b{font-size:15px}
code{font:12px/1.5 ui-monospace,Consolas,monospace;overflow-wrap:anywhere;display:block;margin-top:4px}
.r{font-size:12px;margin-top:6px}
</style></head><body><h1>${e(title)}</h1><p class="w">${e(warning)}</p><div class="g">
''');
  for (final a in accounts) {
    final codes = [for (final r in a.recovery) if (!r.used) r.code];
    out
      ..write('<div class="c">${_svg(toOtpAuth(a))}<div><b>${e(a.title)}</b><br>${a.name == a.title ? '' : e(a.name)}')
      ..write('<code>${e(a.type == OtpType.motp ? hexEncode(a.secret) : base32Encode(a.secret))}</code>')
      ..write(codes.isEmpty ? '' : '<div class="r">${e(recovery)}<code>${codes.map(e).join('<br>')}</code></div>')
      ..write('</div></div>\n');
  }
  return (out..write('</div></body></html>\n')).toString();
}

/// Trang in cho một mảnh khôi phục, để giao mỗi người một tờ.
String buildSharePage(RecoveryShare share, {required String title, required String help}) {
  final e = const HtmlEscape().convert;
  return '''<!DOCTYPE html>
<html><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
<meta name="viewport" content="width=device-width"><title>${e(title)}</title><style>
body{font:16px/1.55 system-ui,sans-serif;color:#131a26;max-width:560px;margin:48px auto;padding:0 20px;text-align:center}
h1{font-size:22px}svg{width:260px;height:260px}code{font:16px/1.7 ui-monospace,Consolas,monospace;overflow-wrap:anywhere}
</style></head><body><h1>HiTechCloud 2FA · ${e(title)}</h1><p>${e(help)}</p>${_svg(share.uri)}<p><code>${e(share.text)}</code></p></body></html>
''';
}

/// Trang in riêng mã dự phòng của một tài khoản. Không có khoá, nên mất tờ giấy không lộ mã theo giờ.
String buildRecoverySheet(Account a, {required String title, required String help}) {
  final e = const HtmlEscape().convert;
  return '''<!DOCTYPE html>
<html><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
<meta name="viewport" content="width=device-width"><title>${e(title)}</title><style>
body{font:15px/1.5 system-ui,sans-serif;color:#131a26;max-width:620px;margin:40px auto;padding:0 20px}
h1{font-size:21px;margin:0}p{color:#4a5568}ul{list-style:none;padding:0;columns:2;column-gap:28px}
li{font:17px/2.1 ui-monospace,Consolas,monospace;break-inside:avoid;overflow-wrap:anywhere}li::before{content:"\\2610\\a0\\a0"}
</style></head><body><h1>${e(a.title)} · ${e(title)}</h1><p>${a.name == a.title ? '' : '${e(a.name)}<br>'}${e(help)}</p>
<ul>${[for (final r in a.recovery) if (!r.used) '<li>${e(r.code)}</li>'].join()}</ul></body></html>
''';
}

/// Phiếu khôi phục khẩn cấp. Không có khoá hay mã nào; mật khẩu chỉ có khi người dùng tự chọn, còn không là một dòng trống
/// để viết tay.
String buildKit({
  required String title,
  required String date,
  required (String, List<String>) steps,
  required (String, List<String>) places,
  required (String, String?) password,
  required (String, List<String>) services,
  required String note,
  String? warning,
}) {
  final e = const HtmlEscape().convert;
  const blank = '<p class="l"></p>';
  final names = {...services.$2}.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return '''<!DOCTYPE html>
<html><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
<meta name="viewport" content="width=device-width"><title>${e(title)}</title><style>
body{font:15px/1.55 system-ui,sans-serif;color:#131a26;max-width:680px;margin:32px auto;padding:0 20px}
h1{font-size:22px;margin:0}h2{font-size:16px;margin:26px 0 6px}.w{color:#b3261e}.l{border-bottom:1px solid #8b95a5;height:30px;margin:0}
ol,ul{margin:0;padding-left:22px}.s{columns:3;overflow-wrap:anywhere}code{font:18px/1.6 ui-monospace,Consolas,monospace;overflow-wrap:anywhere}li{overflow-wrap:anywhere}
</style></head><body><h1>HiTechCloud 2FA · ${e(title)}</h1><p>${e(date)}</p>${warning == null ? '' : '<p class="w">${e(warning)}</p>'}
<h2>${e(steps.$1)}</h2><ol>${[for (final x in steps.$2) '<li>${e(x)}</li>'].join()}</ol>
<h2>${e(places.$1)}</h2>${places.$2.isEmpty ? '' : '<ul>${[for (final x in places.$2) '<li>${e(x)}</li>'].join()}</ul>'}$blank
<h2>${e(password.$1)}</h2>${password.$2 == null ? '$blank$blank' : '<code>${e(password.$2!)}</code>'}
${names.isEmpty ? '' : '<h2>${e(services.$1)}</h2><ul class="s">${[for (final x in names) '<li>${e(x)}</li>'].join()}</ul>'}
<h2>${e(note)}</h2>$blank$blank$blank</body></html>
''';
}

QrImage _qr(String data) => QrImage(QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M));

/// Tệp ZIP, mỗi tài khoản một ảnh PNG. KHÔNG mã hoá.
Uint8List buildQrZip(List<Account> accounts) {
  const scale = 8, margin = 4;
  final width = '${accounts.length}'.length;
  return writeZip({
    for (final (i, a) in accounts.indexed)
      // Số thứ tự đứng đầu nên không bao giờ trùng tên, kể cả khi hai tài khoản giống hệt nhau.
      '${'${i + 1}'.padLeft(width, '0')} ${_safeName(a.name.isEmpty || a.name == a.title ? a.title : '${a.title} - ${a.name}')}.png': () {
        final qr = _qr(toOtpAuth(a)), n = qr.moduleCount, size = (n + 2 * margin) * scale;
        final out = img.Image(width: size, height: size, numChannels: 1);
        for (final p in out) {
          final x = p.x ~/ scale - margin, y = p.y ~/ scale - margin;
          p.r = x >= 0 && y >= 0 && x < n && y < n && qr.isDark(y, x) ? 0 : 255;
        }
        return img.encodePng(out);
      }(),
  });
}

/// Bỏ các ký tự Windows không cho đặt tên tệp.
String _safeName(String s) {
  final clean = s.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_').trim();
  return clean.length > 80 ? String.fromCharCodes(clean.runes.take(80)) : clean;
}

String _svg(String data) {
  final qr = _qr(data), n = qr.moduleCount;
  final path = StringBuffer();
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      if (qr.isDark(y, x)) path.write('M$x ${y}h1v1h-1z');
    }
  }
  return '<svg viewBox="-2 -2 ${n + 4} ${n + 4}" shape-rendering="crispEdges"><path d="$path"/></svg>';
}
