import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/backup.dart';
import '../data/activity.dart';
import '../data/settings.dart';
import '../data/vault.dart';
import 'art.dart';
import 'common.dart';
import 'devices_page.dart';
import 'shares_page.dart';

/// Khung chung cho màn hình chào và màn hình khoá.
class _Gate extends StatelessWidget {
  const _Gate({required this.title, required this.body, required this.children, this.art});
  final String title, body;
  final List<Widget> children;
  final ArtKind? art;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: DecoratedBox(
          // Vệt sáng nhẹ phía sau biểu tượng.
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -.75),
              radius: 1.1,
              colors: [context.colors.primary.withValues(alpha: .13), context.colors.primary.withValues(alpha: 0)],
            ),
          ),
          child: SafeArea(
            child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  art == null ? Image.asset('assets/mark.png', height: 104) : Center(child: Art(art!, size: 196)),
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
    final password = await askPassword(context, title: l.appPassword, body: l.keystoreNeedsPassword, create: true);
    if (password == null) return false;
    await v.create(password: password);
    return true;
  }

  Future<void> _start() async {
    if (!await _mayReplace()) return;
    setState(() => _busy = true);
    try {
      await _create();
    } on Object catch (e) {
      if (mounted) context.toast(describeError(context, e));
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Dữ liệu cũ còn nằm trên máy mà chưa mở được thì hỏi kỹ trước khi thay khoá.
  Future<bool> _mayReplace() async {
    if (context.services.vault.status == VaultStatus.setup) return true;
    final l = context.l10n;
    return await confirm(context, title: l.replaceTitle, body: l.replaceBody, action: l.continueAnyway, danger: true) && mounted;
  }

  Future<void> _restore(Uint8List? bytes) async {
    if (bytes == null || !mounted) return;
    final s = context.services, l = context.l10n;
    List<Account>? accounts;
    final password = await askPassword(context, title: l.restoreTitle, body: l.backupPasswordAsk, abandonable: true, check: (pw) async {
      try {
        (accounts, _) = await BackupEnvelope.decrypt(bytes, pw);
        return null;
      } on WrongPasswordException {
        return l.wrongPassword;
      } on FormatException catch (e) {
        return e.message;
      }
    });
    if (password == null || !mounted || !await _mayReplace() || !await _create()) return;
    await s.vault.restore(accounts!);
    // Dùng lại mật khẩu này để bản sao lưu tự động tiếp tục mở được bằng mật khẩu cũ.
    await s.sync.changePassword(password);
    await s.vault.record(Event.restored, accounts!.length);
  }

  /// Máy mới lấy dữ liệu từ máy đã cài: tạo kho trống rồi ghép nối.
  Future<void> _join() async {
    // Trang chào biến mất ngay khi có kho, nên giữ lại bộ điều hướng.
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      if (await _create()) WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(joinDevice(navigator.context)));
    } on Object catch (e) {
      if (mounted) context.toast(describeError(context, e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pick() async {
    final s = context.services;
    await _restore(await s.vault.withoutAutoLock(() => s.device.pickFile()));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, v = context.services.vault;
    final failed = v.status == VaultStatus.failed, lost = v.status == VaultStatus.lost || failed;
    return _Gate(
      art: lost ? null : ArtKind.welcome,
      title: failed ? l.failedTitle : (lost ? l.lostTitle : 'HiTechCloud 2FA'),
      body: failed ? l.failedBody(describeError(context, v.error!)) : (lost ? l.lostBody : l.welcomeShort),
      children: [
        if (failed) ...[
          FilledButton.icon(onPressed: _busy ? null : v.init, icon: const Icon(Icons.refresh), label: Text(l.retry)),
          const SizedBox(height: 10),
        ],
        if (!lost && _found.isEmpty) ...[
          for (final (icon, text) in [
            (Icons.lock_outline, l.point1),
            (Icons.move_down, l.point2),
            (Icons.cloud_done_outlined, l.point3),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                      color: context.colors.primary.withValues(alpha: .10), borderRadius: BorderRadius.circular(13)),
                  child: Icon(icon, size: 21, color: context.colors.primary),
                ),
                const SizedBox(width: 14),
                Expanded(child: Text(text, style: const TextStyle(height: 1.4))),
              ]),
            ),
          const SizedBox(height: 14),
        ],
        if (_found.isNotEmpty) ...[
          FilledButton.icon(
            onPressed: _busy ? null : () async => _restore(await _found.first.readAsBytes()),
            icon: const Icon(Icons.restore),
            label: Text(l.restoreFound(DateFormat.yMd(Localizations.localeOf(context).toString()).format(BackupService.dateOf(_found.first)))),
          ),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: _busy ? null : _start, child: Text(l.startNew)),
        ] else if (lost)
          OutlinedButton(onPressed: _busy ? null : _start, child: Text(l.startNew))
        else
          FilledButton(onPressed: _busy ? null : _start, child: Text(l.start)),
        if (!lost) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: _busy ? null : _join, icon: const Icon(Icons.devices_outlined), label: Text(l.pairFromOther)),
        ],
        const SizedBox(height: 10),
        TextButton(onPressed: _busy ? null : _pick, child: Text(l.restoreFromFile)),
        TextButton(onPressed: () => context.push(const JoinSharesPage()), child: Text(l.sharesJoin)),
      ],
    );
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
  Timer? _countdown;

  @override
  void initState() {
    super.initState();
    _watchWait();
    if (context.services.vault.deviceAuth) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_device()));
    }
  }

  @override
  void dispose() {
    _countdown?.cancel();
    _password.dispose();
    super.dispose();
  }

  /// Vẽ lại mỗi giây trong lúc đang bị bắt chờ.
  void _watchWait() {
    final s = context.services.settings;
    if (s.retryIn == Duration.zero) return;
    _countdown?.cancel();
    _countdown = Timer.periodic(const Duration(seconds: 1), (t) {
      if (s.retryIn == Duration.zero) {
        t.cancel();
        _error = null;
      }
      setState(() {});
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on Object catch (e) {
      if (mounted) _error = describeError(context, e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _device() async {
    if (_busy || !mounted) return;
    final v = context.services.vault, s = context.services.settings, reason = context.l10n.authReason;
    await _run(() async {
      if (await v.unlockWithDevice(reason)) await _opened(v, s);
    });
  }

  Future<void> _submit() async {
    final v = context.services.vault, s = context.services.settings, l = context.l10n;
    if (_busy || _password.text.isEmpty || s.retryIn > Duration.zero) return;
    await _run(() async {
      try {
        await v.unlockWithPassword(_password.text);
        await _opened(v, s);
      } on WrongPasswordException {
        if (await countFailure(v, s) || !mounted) return;
        _error = l.wrongPassword;
        _password.clear();
        _watchWait();
      }
    });
  }

  static Future<void> _opened(Vault v, Settings s) async {
    final n = s.failures;
    if (n == 0) return;
    s.passwordAccepted();
    await v.record(Event.failedUnlock, n);
  }

  @override
  Widget build(BuildContext context) {
    final v = context.services.vault, l = context.l10n, wait = context.services.settings.retryIn;
    final error = wait > Duration.zero ? l.retryIn(formatWait(wait)) : _error;
    return _Gate(art: ArtKind.lock, title: l.locked, body: l.lockedBody, children: [
      if (v.hasPassword) ...[
        PasswordField(controller: _password, label: l.password, error: error, autofocus: !v.deviceAuth, onSubmitted: (_) => _submit()),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _busy || wait > Duration.zero ? null : _submit,
          child: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(l.unlock),
        ),
      ],
      if (v.deviceAuth) ...[
        if (!v.hasPassword && _error != null)
          Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: context.colors.error))),
        const SizedBox(height: 10),
        v.hasPassword
            ? OutlinedButton.icon(onPressed: _busy ? null : _device, icon: const Icon(Icons.fingerprint), label: Text(l.useDeviceUnlock))
            : FilledButton.icon(onPressed: _busy ? null : _device, icon: const Icon(Icons.fingerprint), label: Text(l.unlock)),
      ],
    ]);
  }
}

/// Màn hình của cửa sổ thứ hai trên máy tính.
class AlreadyRunningPage extends StatelessWidget {
  const AlreadyRunningPage({super.key});

  @override
  Widget build(BuildContext context) => _Gate(
        title: context.l10n.runningTitle,
        body: context.l10n.runningBody,
        children: [FilledButton(onPressed: () => exit(0), child: Text(context.l10n.close))],
      );
}
