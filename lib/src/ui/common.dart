import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../data/backup.dart';
import '../data/settings.dart';
import '../data/sync.dart';
import '../data/vault.dart';
import '../platform/device.dart';

/// Các dịch vụ dùng chung, truyền xuống cây giao diện.
class Services extends InheritedWidget {
  const Services({
    super.key,
    required this.vault,
    required this.settings,
    required this.sync,
    required this.backup,
    required this.device,
    required super.child,
  });
  final Vault vault;
  final Settings settings;
  final SyncService sync;
  final BackupService backup;
  final Device device;

  @override
  bool updateShouldNotify(Services old) => false;
}

extension AppContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
  Services get services => getInheritedWidgetOfExactType<Services>()!;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get texts => Theme.of(this).textTheme;

  void toast(String text, {SnackBarAction? action}) => ScaffoldMessenger.of(this)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
        content: Text(text), action: action, persist: false, duration: Duration(seconds: action == null ? 4 : 8), width: MediaQuery.sizeOf(this).width > 640 ? 480 : null));

  Future<T?> push<T>(Widget page) =>
      Navigator.of(this).push<T>(MaterialPageRoute(builder: (_) => page));
}

/// Thông báo lỗi để đọc được, không lộ chi tiết kỹ thuật.
String describeError(BuildContext context, Object e) => switch (e) {
      final FormatException f => f.message,
      WrongPasswordException() || RemoteException() || RemoteConflict() => '$e',
      _ => context.l10n.errorUnknown('$e'),
    };

DateTime Function() clockOf(Settings s) =>
    () => DateTime.now().add(Duration(milliseconds: s.clockOffset));

Timer? _clipboardTimer;

/// Chép mã, rồi xoá khỏi bộ nhớ tạm sau thời gian đã đặt nếu nội dung chưa bị thay.
Future<void> copyCode(Settings settings, String code) async {
  await Clipboard.setData(ClipboardData(text: code));
  _clipboardTimer?.cancel();
  if (settings.clearClipboard == 0) return;
  _clipboardTimer = Timer(Duration(seconds: settings.clearClipboard), () async {
    final now = await Clipboard.getData(Clipboard.kTextPlain);
    // Android chặn đọc bộ nhớ tạm khi ứng dụng ở nền: đọc ra null thì vẫn xoá.
    if (now?.text == null || now!.text == code) await Clipboard.setData(const ClipboardData(text: ''));
  });
}

Future<bool> confirm(BuildContext context, {required String title, required String body, required String action, bool danger = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Text(body)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.cancel)),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: c.colors.error, foregroundColor: c.colors.onError) : null,
            onPressed: () => Navigator.pop(c, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Hỏi mật khẩu. [check] trả về thông báo lỗi, hoặc null nếu chấp nhận.
Future<String?> askPassword(
  BuildContext context, {
  required String title,
  String? body,
  bool create = false,
  int minLength = 8,
  Future<String?> Function(String)? check,
}) =>
    showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _PasswordDialog(title, body, create, minLength, check));

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog(this.title, this.body, this.create, this.minLength, this.check);
  final String title;
  final String? body;
  final bool create;
  final int minLength;
  final Future<String?> Function(String)? check;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _first = TextEditingController(), _second = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l = context.l10n, text = _first.text;
    String? error;
    if (text.isEmpty) return;
    if (widget.create && text.length < widget.minLength) {
      error = l.passwordTooShort(widget.minLength);
    } else if (widget.create && text != _second.text) {
      error = l.passwordMismatch;
    } else if (widget.check != null) {
      setState(() => _busy = true);
      error = await widget.check!(text);
      if (!mounted) return;
    }
    if (error == null) return Navigator.pop(context, text);
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, spacing: 14, children: [
            if (widget.body != null) Text(widget.body!),
            PasswordField(
                controller: _first,
                label: l.password,
                error: _error,
                autofocus: true,
                onSubmitted: widget.create ? null : (_) => _submit()),
            if (widget.create)
              PasswordField(controller: _second, label: l.passwordAgain, onSubmitted: (_) => _submit()),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(l.ok),
        ),
      ],
    );
  }
}

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.controller, required this.label, this.error, this.autofocus = false, this.onSubmitted});
  final TextEditingController controller;
  final String label;
  final String? error;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextField(
        controller: widget.controller,
        obscureText: _hidden,
        autofocus: widget.autofocus,
        enableSuggestions: false,
        autocorrect: false,
        onSubmitted: widget.onSubmitted,
        decoration: InputDecoration(
          labelText: widget.label,
          errorText: widget.error,
          errorMaxLines: 3,
          suffixIcon: IconButton(
            tooltip: _hidden ? context.l10n.showPassword : context.l10n.hidePassword,
            icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
            onPressed: () => setState(() => _hidden = !_hidden),
          ),
        ),
      );
}

/// Xác nhận lại người dùng trước khi lộ khoá. Không hỏi nếu ứng dụng không đặt khoá.
Future<bool> reauthenticate(BuildContext context) async {
  final v = context.services.vault, l = context.l10n;
  if (!v.hasLock) return true;
  if (v.deviceAuth && await v.withoutAutoLock(() => v.device.authenticate(l.authReason))) return true;
  if (!v.hasPassword || !context.mounted) return false;
  return await askPassword(context,
          title: l.confirmItsYou, check: (p) async => await v.checkPassword(p) ? null : l.wrongPassword) !=
      null;
}

/// Trang có nội dung ở giữa, rộng tối đa 640 để dễ đọc trên màn hình lớn.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 32)});
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640), child: ListView(padding: padding, children: children)),
        ),
      );
}

/// Nhóm các dòng cài đặt trong một thẻ bo góc.
class Section extends StatelessWidget {
  const Section({super.key, this.title, required this.children, this.footer});
  final String? title, footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
              child: Text(title!, style: context.texts.titleSmall?.copyWith(color: context.colors.primary, fontWeight: FontWeight.w600)),
            ),
          Material(
            color: context.colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: Column(children: children),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
              child: Text(footer!, style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
            ),
        ]),
      );
}
