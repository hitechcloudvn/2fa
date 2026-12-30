import 'dart:convert';

import 'package:authcore/authcore.dart';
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

String _svg(String data) {
  final qr = QrImage(QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M)), n = qr.moduleCount;
  final path = StringBuffer();
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      if (qr.isDark(y, x)) path.write('M$x ${y}h1v1h-1z');
    }
  }
  return '<svg viewBox="-2 -2 ${n + 4} ${n + 4}" shape-rendering="crispEdges"><path d="$path"/></svg>';
}
