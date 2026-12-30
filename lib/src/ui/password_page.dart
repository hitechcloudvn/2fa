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
  double _words = 4;
  bool _phrase = false;
  late String _password = generatePassword(20, _sets);

  void _again() => setState(() => _password = _phrase ? generatePassphrase(_words.round()) : generatePassword(_length.round(), _sets));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors, bits = _phrase ? passphraseBits(_words.round()) : passwordBits(_length.round(), _sets);
    final (level, color) = bits < 60 ? (l.weak, c.error) : (bits < 90 ? (l.good, c.tertiary) : (l.strong, c.primary));
    return Scaffold(
      appBar: AppBar(title: Text(l.passwordMaker)),
      body: PageBody(
        children: [
          SegmentedButton(
            segments: [
              ButtonSegment(value: false, icon: const Icon(Icons.password), label: Text(l.passRandom)),
              ButtonSegment(value: true, icon: const Icon(Icons.short_text), label: Text(l.passPhrase)),
            ],
            selected: {_phrase},
            onSelectionChanged: (x) {
              _phrase = x.single;
              _again();
            },
          ),
          const SizedBox(height: 18),
          Section(
            footer: _phrase ? l.passPhraseHelp : l.passwordMakerHelp,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                // Mật khẩu dài với chữ to cần nhiều hơn ba dòng, đừng để phần cuối bị khuất.
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 84),
                  child: Center(
                    child: SelectableText.rich(
                      TextSpan(
                        children: [
                          // Tô màu số và ký hiệu để dễ đọc khi gõ tay.
                          for (final ch in _password.split(''))
                            TextSpan(
                              text: ch,
                              style: TextStyle(
                                color: CharSet.digits.chars.contains(ch) ? c.primary : (!_phrase && CharSet.symbols.chars.contains(ch) ? c.error : null),
                              ),
                            ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      style: context.texts.titleLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 1),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: LinearProgressIndicator(value: (bits / 128).clamp(0, 1), color: color, minHeight: 6, borderRadius: BorderRadius.circular(6)),
                    ),
                    Text(
                      level,
                      style: TextStyle(color: color, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(onPressed: _again, icon: const Icon(Icons.refresh), label: Text(l.newOne)),
                    ),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          unawaited(copyCode(context.services.settings, _password));
                          context.toast(l.copied);
                        },
                        icon: const Icon(Icons.copy),
                        label: Text(l.copy),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_phrase)
            Section(
              children: [
                ListTile(
                  title: Text(l.passWords(_words.round())),
                  subtitle: Slider(
                    value: _words,
                    min: 3,
                    max: 8,
                    divisions: 5,
                    label: '${_words.round()}',
                    onChanged: (v) {
                      _words = v;
                      _again();
                    },
                  ),
                ),
              ],
            )
          else
            Section(
              children: [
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
                    },
                  ),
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
                          },
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
