import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../data/backup.dart';
import '../data/vault.dart';
import 'common.dart';

/// Khung chung cho màn hình chào và màn hình khoá.
class _Gate extends StatelessWidget {
  const _Gate({required this.title, required this.body, required this.children});
  final String title, body;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Image.asset('assets/mark.png', height: 104),
                  const SizedBox(height: 22),
                  Text(title, textAlign: TextAlign.center, style: context.texts.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Text(body, textAlign: TextAlign.center, style: TextStyle(color: context.colors.onSurfaceVariant, height: 1.5)),
                  const SizedBox(height: 30),
                  ...children,
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Lần đầu mở, hoặc cài lại và cần khôi phục.
class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  List<File> _found = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(BackupService.list(BackupService.defaultFolder(context.services.vault.dir)).then((f) {
      if (mounted) setState(() => _found = f);
    }));
  }

  /// Tạo kho rồi [then]. Máy không có kho khoá thì hỏi mật khẩu.
  Future<bool> _create() async {
    final v = context.services.vault, l = context.l10n;
    try {
      await v.create();
      return true;
    } on Object catch (e) {
      debugPrint('Không dùng được kho khoá của máy: $e');
    }
    if (!mounted) return false;
    final password = await askPassword(context, title: l.appPassword, body: l.keystoreNeedsPassword, create: true, minLength: 8);
    if (password == null) return false;
    await v.create(password: password);
    return true;
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    await _create();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _restore(Uint8List? bytes) async {
    if (bytes == null || !mounted) return;
    final s = context.services, l = context.l10n;
    List<Account>? accounts;
    final password = await askPassword(context, title: l.restoreTitle, body: l.backupPasswordAsk, check: (pw) async {
      try {
        (accounts, _) = await BackupEnvelope.decrypt(bytes, pw);
        return null;
      } on WrongPasswordException {
        return l.wrongPassword;
      } on FormatException catch (e) {
        return e.message;
      }
    });
    if (password == null || !mounted || !await _create()) return;
    await s.vault.restore(accounts!);
    // Dùng lại mật khẩu này để bản sao lưu tự động tiếp tục mở được bằng mật khẩu cũ.
    await s.sync.changePassword(password);
  }

  Future<void> _pick() async {
    final s = context.services;
    await _restore(await s.vault.withoutAutoLock(() => s.device.pickFile()));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, lost = context.services.vault.status == VaultStatus.lost;
    return _Gate(
      title: lost ? l.lostTitle : 'HiTechCloud 2FA',
      body: lost ? l.lostBody : l.welcomeBody,
      children: [
        if (_found.isNotEmpty) ...[
          FilledButton.icon(
            onPressed: _busy ? null : () async => _restore(await _found.first.readAsBytes()),
            icon: const Icon(Icons.restore),
            label: Text(l.restoreFound(_backupDate(_found.first))),
          ),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: _busy ? null : _start, child: Text(l.startNew)),
        ] else
          FilledButton(onPressed: _busy ? null : _start, child: Text(lost ? l.startNew : l.start)),
        const SizedBox(height: 10),
        TextButton(onPressed: _busy ? null : _pick, child: Text(l.restoreFromFile)),
      ],
    );
  }

  static String _backupDate(File f) {
    final d = RegExp(r'(\d{4})(\d\d)(\d\d)').firstMatch(p.basename(f.path))!;
    return '${d[3]}/${d[2]}/${d[1]}';
  }
}

class LockPage extends StatefulWidget {
  const LockPage({super.key});

  @override
  State<LockPage> createState() => _LockPageState();
}

class _LockPageState extends State<LockPage> {
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;
  int _failures = 0;

  @override
  void initState() {
    super.initState();
    if (context.services.vault.deviceAuth) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_device()));
    }
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _device() async {
    if (_busy || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.services.vault.unlockWithDevice(context.l10n.authReason);
    } on Exception catch (e) {
      if (mounted) _error = describeError(context, e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _submit() async {
    if (_busy || _password.text.isEmpty) return;
    final v = context.services.vault, l = context.l10n;
    setState(() => _busy = true);
    try {
      await v.unlockWithPassword(_password.text);
    } on WrongPasswordException {
      _failures++;
      // Chậm dần sau vài lần sai để nản lòng người dò tay.
      if (_failures > 4) await Future<void>.delayed(Duration(seconds: (_failures - 4) * 5));
      if (!mounted) return;
      _error = l.wrongPassword;
      _password.clear();
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final v = context.services.vault, l = context.l10n;
    return _Gate(title: l.locked, body: l.lockedBody, children: [
      if (v.hasPassword) ...[
        PasswordField(controller: _password, label: l.password, error: _error, autofocus: !v.deviceAuth, onSubmitted: (_) => _submit()),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(l.unlock),
        ),
      ],
      if (v.deviceAuth) ...[
        const SizedBox(height: 10),
        v.hasPassword
            ? OutlinedButton.icon(onPressed: _busy ? null : _device, icon: const Icon(Icons.fingerprint), label: Text(l.useDeviceUnlock))
            : FilledButton.icon(onPressed: _busy ? null : _device, icon: const Icon(Icons.fingerprint), label: Text(l.unlock)),
      ],
    ]);
  }
}
