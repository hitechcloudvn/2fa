import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import 'common.dart';

/// Tạo mật khẩu ngẫu nhiên ngay trên máy. Không lưu lại ở đâu.
class PasswordPage extends StatefulWidget {
  const PasswordPage({super.key});

  @override
  State<PasswordPage> createState() => _PasswordPageState();
}

class _PasswordPageState extends State<PasswordPage> {
  double _length = 20;
  final _sets = CharSet.values.toSet();
  late String _password = generatePassword(20, _sets);

  void _again() => setState(() => _password = generatePassword(_length.round(), _sets));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors, bits = passwordBits(_length.round(), _sets);
    final (level, color) = bits < 60 ? (l.weak, c.error) : (bits < 90 ? (l.good, c.tertiary) : (l.strong, c.primary));
    return Scaffold(
      appBar: AppBar(title: Text(l.passwordMaker)),
      body: PageBody(children: [
        Section(footer: l.passwordMakerHelp, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            child: SizedBox(
              height: 84,
              child: Center(
                child: SelectableText.rich(
                  TextSpan(children: [
                    // Tô màu số và ký hiệu để dễ đọc khi gõ tay.
                    for (final ch in _password.split(''))
                      TextSpan(
                          text: ch,
                          style: TextStyle(
                              color: CharSet.digits.chars.contains(ch) ? c.primary : (CharSet.symbols.chars.contains(ch) ? c.error : null))),
                  ]),
                  textAlign: TextAlign.center,
                  style: context.texts.titleLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 1),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(spacing: 12, children: [
              Expanded(
                  child: LinearProgressIndicator(value: (bits / 128).clamp(0, 1), color: color, minHeight: 6, borderRadius: BorderRadius.circular(6))),
              Text(level, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(spacing: 10, children: [
              Expanded(child: OutlinedButton.icon(onPressed: _again, icon: const Icon(Icons.refresh), label: Text(l.newOne))),
              Expanded(
                child: FilledButton.icon(
                    onPressed: () {
                      unawaited(copyCode(context.services.settings, _password));
                      context.toast(l.copied);
                    },
                    icon: const Icon(Icons.copy),
                    label: Text(l.copy)),
              ),
            ]),
          ),
        ]),
        Section(children: [
          ListTile(
            title: Text(l.length(_length.round())),
            subtitle: Slider(
                value: _length,
                min: 8,
                max: 64,
                divisions: 56,
                label: '${_length.round()}',
                onChanged: (v) {
                  _length = v;
                  _again();
                }),
          ),
          for (final s in CharSet.values)
            SwitchListTile(
                title: Text(switch (s) {
                  CharSet.lower => l.setLower,
                  CharSet.upper => l.setUpper,
                  CharSet.digits => l.setDigits,
                  CharSet.symbols => l.setSymbols,
                }),
                value: _sets.contains(s),
                onChanged: _sets.length == 1 && _sets.contains(s)
                    ? null
                    : (on) {
                        on ? _sets.add(s) : _sets.remove(s);
                        _again();
                      }),
        ]),
      ]),
    );
  }
}
