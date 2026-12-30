import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import 'common.dart';

/// Xem một mật khẩu mạnh tới đâu và đã từng bị lộ chưa. Mật khẩu chỉ nằm trong ô nhập, không lưu và không gửi đi.
class PasswordCheckPage extends StatefulWidget {
  const PasswordCheckPage({super.key, this.client});

  /// Để kiểm thử thay mạng thật.
  final http.Client? client;

  @override
  State<PasswordCheckPage> createState() => _PasswordCheckPageState();
}

class _PasswordCheckPageState extends State<PasswordCheckPage> {
  final _text = TextEditingController();
  String _last = '';
  bool _busy = false, _failed = false;

  /// Số lần thấy trong các vụ lộ. Null là chưa tra.
  int? _leaks;

  @override
  void initState() {
    super.initState();
    _text.addListener(() {
      if (_text.text == _last) return;
      // Sửa mật khẩu thì kết quả tra cũ không còn đúng.
      setState(() {
        _last = _text.text;
        _leaks = null;
        _failed = false;
      });
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _lookUp() async {
    final asked = _text.text, client = widget.client ?? http.Client();
    setState(() {
      _busy = true;
      _failed = false;
    });
    int? n;
    try {
      n = await breachCount(client, asked);
    } on Exception {
      n = null;
    } finally {
      if (widget.client == null) client.close();
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (_text.text != asked) return;
      _leaks = n;
      _failed = n == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors, r = estimatePassword(_text.text), empty = _text.text.isEmpty, leaks = _leaks;
    final leaked = (leaks ?? 0) > 0;
    // Mật khẩu đã lộ thì dài mấy cũng là yếu: kẻ gian thử danh sách lộ trước tiên.
    final (level, color) = leaked || r.bits < 45 ? (l.weak, c.error) : (r.bits < 70 ? (l.good, c.tertiary) : (l.strong, c.primary));
    return Scaffold(
      appBar: AppBar(title: Text(l.ctCheckTitle)),
      body: PageBody(children: [
        PasswordField(controller: _text, label: l.password, autofocus: true),
        const SizedBox(height: 18),
        if (!empty) ...[
          Section(footer: l.ctCheckHelp, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              child: Row(spacing: 12, children: [
                Expanded(
                    child: LinearProgressIndicator(
                        value: leaked ? .04 : (r.bits / 110).clamp(.04, 1), color: color, minHeight: 6, borderRadius: BorderRadius.circular(6))),
                Text(level, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
              ]),
            ),
            ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: Text(l.ctCrackTitle),
                subtitle: Text(switch (r.crackTime) {
                  CrackTime.instant => l.ctCrackInstant,
                  CrackTime.hours => l.ctCrackHours,
                  CrackTime.months => l.ctCrackMonths,
                  CrackTime.years => l.ctCrackYears,
                  CrackTime.centuries => l.ctCrackCenturies,
                })),
            for (final f in r.flaws)
              ListTile(
                  dense: true,
                  leading: Icon(Icons.warning_amber, color: c.error),
                  title: Text(switch (f) {
                    PasswordFlaw.short => l.ctFlawShort,
                    PasswordFlaw.common => l.ctFlawCommon,
                    PasswordFlaw.sequence => l.ctFlawSequence,
                    PasswordFlaw.keyboard => l.ctFlawKeyboard,
                    PasswordFlaw.repeated => l.ctFlawRepeated,
                    PasswordFlaw.date => l.ctFlawDate,
                    PasswordFlaw.onlyDigits => l.ctFlawDigits,
                  })),
          ]),
          Section(title: l.ctLeakTitle, footer: l.ctLeakHelp, children: [
            if (leaks != null)
              ListTile(
                  leading: Icon(leaked ? Icons.gpp_bad_outlined : Icons.verified_user_outlined, color: leaked ? c.error : c.primary),
                  title: Text(leaked
                      ? l.ctLeakFound(NumberFormat.decimalPattern(Localizations.localeOf(context).toString()).format(leaks))
                      : l.ctLeakNone)),
            if (_failed) ListTile(leading: Icon(Icons.cloud_off, color: c.error), title: Text(l.ctLeakFailed)),
            if (leaks == null)
              Padding(
                padding: const EdgeInsets.all(14),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                      onPressed: _busy ? null : () => unawaited(_lookUp()),
                      icon: _busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.travel_explore),
                      label: Text(l.ctLeakAsk)),
                ),
              ),
          ]),
        ] else
          Text(l.ctCheckHelp, style: TextStyle(color: c.onSurfaceVariant, height: 1.5)),
      ]),
    );
  }
}
