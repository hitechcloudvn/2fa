import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import 'common.dart';
import 'password_check_page.dart';

enum _Kind { random, phrase, pin, username }

/// Tạo mật khẩu, mã PIN và tên đăng nhập ngẫu nhiên ngay trên máy. Không lưu lại ở đâu.
class PasswordPage extends StatefulWidget {
  const PasswordPage({super.key});

  @override
  State<PasswordPage> createState() => _PasswordPageState();
}

class _PasswordPageState extends State<PasswordPage> {
  double _length = 20, _words = 4, _pin = 6, _syllables = 3;
  final _sets = CharSet.values.toSet();
  bool _lookAlikes = false, _numbers = true;
  _Kind _kind = _Kind.random;
  late String _password = _make();

  String _make() => switch (_kind) {
        _Kind.random => generatePassword(_length.round(), _sets, lookAlikes: _lookAlikes),
        _Kind.phrase => generatePassphrase(_words.round()),
        _Kind.pin => generatePin(_pin.round()),
        _Kind.username => generateUsername(syllables: _syllables.round(), digits: _numbers ? 2 : 0),
      };

  void _again([VoidCallback? change]) => setState(() {
        change?.call();
        _password = _make();
      });

  Widget _slider(String title, double value, int min, int max, ValueChanged<double> onChanged) => ListTile(
        title: Text(title),
        subtitle: Slider(
            value: value, min: min + .0, max: max + .0, divisions: max - min, label: '${value.round()}', onChanged: (v) => _again(() => onChanged(v))),
      );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors;
    // PIN và tên đăng nhập không đo bằng độ dài khoá: PIN dựa vào việc bị khoá sau vài lần sai.
    final bits = switch (_kind) {
      _Kind.random => passwordBits(_length.round(), _sets, lookAlikes: _lookAlikes),
      _Kind.phrase => passphraseBits(_words.round()),
      _ => null,
    };
    final (level, color) = (bits ?? 0) < 60 ? (l.weak, c.error) : (bits! < 90 ? (l.good, c.tertiary) : (l.strong, c.primary));
    return Scaffold(
      appBar: AppBar(title: Text(l.passwordMaker)),
      body: PageBody(children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in _Kind.values)
            ChoiceChip(
              avatar: Icon(
                  switch (k) { _Kind.random => Icons.password, _Kind.phrase => Icons.short_text, _Kind.pin => Icons.dialpad, _Kind.username => Icons.alternate_email },
                  size: 18),
              label: Text(switch (k) { _Kind.random => l.passRandom, _Kind.phrase => l.passPhrase, _Kind.pin => l.ctPin, _Kind.username => l.username }),
              selected: _kind == k,
              showCheckmark: false,
              onSelected: (_) => _again(() => _kind = k),
            ),
        ]),
        const SizedBox(height: 18),
        Section(
          footer: switch (_kind) {
            _Kind.random => _lookAlikes ? null : l.passwordMakerHelp,
            _Kind.phrase => l.passPhraseHelp,
            _Kind.pin => l.ctPinHelp,
            _Kind.username => l.ctUsernameHelp,
          },
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 84),
                child: Center(
                  child: SelectableText.rich(
                    TextSpan(children: [
                      // Tô màu số và ký hiệu để dễ đọc khi gõ tay.
                      for (final ch in _password.split(''))
                        TextSpan(
                            text: ch,
                            style: TextStyle(
                                color: _kind == _Kind.pin
                                    ? null
                                    : CharSet.digits.all.contains(ch)
                                        ? c.primary
                                        : (_kind == _Kind.random && CharSet.symbols.all.contains(ch) ? c.error : null))),
                    ]),
                    textAlign: TextAlign.center,
                    style: context.texts.titleLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: _kind == _Kind.pin ? 6 : 1),
                  ),
                ),
              ),
            ),
            if (bits != null)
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
                    label: Text(l.copy),
                  ),
                ),
              ]),
            ),
          ],
        ),
        Section(children: switch (_kind) {
          _Kind.phrase => [_slider(l.passWords(_words.round()), _words, 3, 8, (v) => _words = v)],
          _Kind.pin => [_slider(l.length(_pin.round()), _pin, 4, 12, (v) => _pin = v)],
          _Kind.username => [
              _slider(l.length(_password.length), _syllables, 2, 5, (v) => _syllables = v),
              SwitchListTile(title: Text(l.ctUsernameDigits), value: _numbers, onChanged: (x) => _again(() => _numbers = x)),
            ],
          _Kind.random => [
              _slider(l.length(_length.round()), _length, 8, 64, (v) => _length = v),
              for (final s in CharSet.values)
                SwitchListTile(
                  title: Text(switch (s) {
                    CharSet.lower => l.setLower,
                    CharSet.upper => l.setUpper,
                    CharSet.digits => l.setDigits,
                    CharSet.symbols => l.setSymbols,
                  }),
                  value: _sets.contains(s),
                  onChanged: _sets.length == 1 && _sets.contains(s) ? null : (on) => _again(() => on ? _sets.add(s) : _sets.remove(s)),
                ),
              SwitchListTile(
                  title: Text(l.ctAvoidLookAlikes),
                  subtitle: const Text('0 O o  1 l I |'),
                  value: !_lookAlikes,
                  onChanged: (x) => _again(() => _lookAlikes = !x)),
            ],
        }),
        Section(children: [
          ListTile(
              leading: const Icon(Icons.speed),
              title: Text(l.ctCheckTitle),
              subtitle: Text(l.ctCheckBody),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(const PasswordCheckPage())),
        ]),
      ]),
    );
  }
}
