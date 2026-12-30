import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import 'account_card.dart' show groupCode;
import 'common.dart';

/// Các thông số của mã, viết gọn: `SHA1 · 6 chữ số · 30 giây`.
String describeCode(AppLocalizations l, Account a) => [
      switch (a.type) {
        OtpType.totp => 'TOTP',
        OtpType.hotp => 'HOTP',
        OtpType.steam => 'Steam Guard',
        OtpType.motp => 'mOTP',
        OtpType.yandex => 'Yandex Key',
      },
      if (a.type == OtpType.totp || a.type == OtpType.hotp) ...[a.algorithm.label, l.ctDigits(a.digits)],
      a.type == OtpType.hotp ? '${l.counter} ${a.counter}' : l.seconds(a.period),
    ].join(' · ');

/// Mã đang chạy của một tài khoản chưa lưu, và ô đối chiếu với mã mà nơi khác đang hiện.
class CodeTest extends StatefulWidget {
  const CodeTest({super.key, required this.account, this.onApply});
  final Account account;

  /// Nhận thiết lập dò được. Null là chỉ báo đúng hay sai, không cho đổi.
  final ValueChanged<Account>? onApply;

  @override
  State<CodeTest> createState() => _CodeTestState();
}

class _CodeTestState extends State<CodeTest> {
  final _other = TextEditingController();
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    _other.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    _other.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors, a = widget.account, s = context.services.settings, now = clockOf(s)();
    final typed = _other.text.replaceAll(RegExp(r'[\s\-]'), '');
    final found = typed.length < 5 ? null : findSettings(a, typed, now);
    final same = found?.where((x) => x.sameSecretAs(a)).firstOrNull, other = same == null ? found?.firstOrNull : null;
    final (icon, color, text) = found == null
        ? (Icons.info_outline, c.onSurfaceVariant, l.ctTestHelp)
        : same != null
            ? (Icons.check_circle, c.primary, l.ctTestOk)
            : other != null
                ? (Icons.tune, c.tertiary, l.ctTestOther(describeCode(l, other)))
                : (Icons.error_outline, c.error, l.ctTestBad);
    return Section(title: l.ctTestTitle, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
          Row(children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(groupCode(generateCode(a, now), s.grouping),
                    style: context.texts.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w600, color: c.primary, letterSpacing: 2, fontFeatures: const [FontFeature.tabularFigures()])),
              ),
            ),
            if (a.isTimeBased) ...[const SizedBox(width: 12), Text(l.seconds((remaining(a, now).inMilliseconds / 1000).ceil()), style: TextStyle(color: c.onSurfaceVariant))],
          ]),
          TextField(
              controller: _other,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(labelText: l.ctTestLabel, isDense: true)),
          Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
            Icon(icon, size: 20, color: color),
            Expanded(child: Text(text, style: context.texts.bodySmall?.copyWith(color: color == c.onSurfaceVariant ? color : c.onSurface))),
          ]),
          if (other != null && widget.onApply != null)
            FilledButton.tonalIcon(onPressed: () => widget.onApply!(other), icon: const Icon(Icons.auto_fix_high), label: Text(l.ctTestApply)),
        ]),
      ),
    ]);
  }
}
