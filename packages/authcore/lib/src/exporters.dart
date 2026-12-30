import 'dart:convert';

import 'account.dart';
import 'base32.dart';
import 'otp.dart';
import 'otpauth_uri.dart';

/// Mỗi dòng một địa chỉ `otpauth://`. Hầu hết ứng dụng 2FA nhập được, nhưng KHÔNG mã hoá.
String exportUriList(List<Account> accounts) => '${accounts.map(toOtpAuth).join('\n')}\n';

/// Kho Aegis không mã hoá. Bitwarden, Ente, 2FAS và Stratum đều nhập được định dạng này.
String exportAegis(List<Account> accounts) => const JsonEncoder.withIndent('  ').convert({
      'version': 1,
      'header': {'slots': null, 'params': null},
      'db': {
        'version': 3,
        'entries': [
          for (final a in accounts)
            {
              'type': a.type.name,
              'uuid': '${a.id.substring(0, 8)}-${a.id.substring(8, 12)}-${a.id.substring(12, 16)}'
                  '-${a.id.substring(16, 20)}-${a.id.substring(20)}',
              'name': a.name,
              'issuer': a.issuer,
              'note': a.note,
              'favorite': a.pinned,
              'icon': null,
              'groups': <String>[],
              'info': {
                'secret': a.type == OtpType.motp ? hexEncode(a.secret) : base32Encode(a.secret),
                'algo': switch (a.type) { OtpType.motp => 'MD5', OtpType.yandex => 'SHA256', _ => a.algorithm.label },
                'digits': a.digits,
                if (a.type == OtpType.hotp) 'counter': a.counter else 'period': a.period,
                if (a.type == OtpType.motp || a.type == OtpType.yandex) 'pin': a.pin,
              },
            },
        ],
        'groups': <Object>[],
        'icons_optimized': true,
      },
    });
