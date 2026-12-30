import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../data/backup.dart';
import '../data/browser.dart';
import '../data/settings.dart';
import '../data/sync.dart';
import '../data/vault.dart';
import '../platform/bridge.dart';
import '../platform/device.dart';

/// Các dịch vụ dùng chung, truyền xuống cây giao diện.
class Services extends InheritedWidget {
  const Services({
    super.key,
    required this.vault,
    required this.settings,
    required this.sync,
    required this.backup,
    required this.browser,
    required this.device,
    required super.child,
  });
  final Vault vault;
  final Settings settings;
  final SyncService sync;
  final BackupService backup;
  final BrowserService browser;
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
      WrongPasswordException() || RemoteException() || RemoteConflict() || PairingRefused() || PairingExpired() => '$e',
      _ => context.l10n.errorUnknown('$e'),
    };

DateTime Function() clockOf(Settings s) =>
    () => DateTime.now().add(Duration(milliseconds: s.clockOffset));

String formatTime(BuildContext context, DateTime t) =>
    DateFormat.yMd(Localizations.localeOf(context).toString()).add_Hm().format(t);

Timer? _clipboardTimer;

/// Chép mã, rồi xoá khỏi bộ nhớ tạm sau thời gian đã đặt nếu nội dung chưa bị thay.
Future<void> copyCode(Settings settings, String code) async {
  await Bridge.copySecret(code, settings.clearClipboard);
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

/// Hỏi một dòng chữ. Trả về null nếu huỷ hoặc để trống.
Future<String?> askText(BuildContext context, {required String title, required String label, String? body, String? help, String initial = ''}) async {
  final field = TextEditingController(text: initial);
  final text = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, spacing: 16, children: [
          if (body != null) Text(body),
          TextField(
              controller: field,
              autofocus: true,
              decoration: InputDecoration(labelText: label, helperText: help, helperMaxLines: 3),
              onSubmitted: (s) => Navigator.pop(c, s)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(c.l10n.cancel)),
        FilledButton(onPressed: () => Navigator.pop(c, field.text), child: Text(c.l10n.save)),
      ],
    ),
  );
  return text == null || text.trim().isEmpty ? null : text.trim();
}

/// Độ dài tối thiểu của mọi mật khẩu đặt trong ứng dụng.
const minPassword = 8;

/// Hỏi mật khẩu. [check] trả về thông báo lỗi, hoặc null nếu chấp nhận. [abandonable] cho phép bấm Huỷ
/// khi đang tính, dùng khi [check] chỉ đọc chứ không thay đổi gì.
Future<String?> askPassword(
  BuildContext context, {
  required String title,
  String? body,
  bool create = false,
  Future<String?> Function(String)? check,
  bool abandonable = false,
}) =>
    showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _PasswordDialog(title, body, create, check, abandonable));

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog(this.title, this.body, this.create, this.check, this.abandonable);
  final String title;
  final String? body;
  final bool create, abandonable;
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
    if (widget.create && text.length < minPassword) {
      error = l.passwordTooShort(minPassword);
    } else if (widget.create && text != _second.text) {
      error = l.passwordMismatch;
    } else if (widget.check != null) {
      setState(() => _busy = true);
      try {
        error = await widget.check!(text);
      } on Object catch (e) {
        if (mounted) error = describeError(context, e);
      }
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
        TextButton(onPressed: _busy && !widget.abandonable ? null : () => Navigator.pop(context), child: Text(l.cancel)),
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

/// Xác nhận lại người dùng trước khi lộ khoá hoặc xoá hẳn. Không hỏi nếu ứng dụng không đặt khoá.
Future<bool> reauthenticate(BuildContext context) async {
  final v = context.services.vault, s = context.services.settings, l = context.l10n;
  if (!v.hasLock) return true;
  if (v.deviceAuth && await v.withoutAutoLock(() => v.device.authenticate(l.authReason))) return true;
  if (!v.hasPassword || !context.mounted) return false;
  return await askPassword(context, title: l.confirmItsYou, check: (p) async {
        if (s.retryIn > Duration.zero) return l.retryIn(formatWait(s.retryIn));
        if (await v.checkPassword(p)) {
          s.passwordAccepted();
          return null;
        }
        if (await countFailure(v, s)) return null;
        return l.wrongPassword;
      }) !=
      null &&
      v.status == VaultStatus.unlocked;
}

/// Ghi nhận một lần nhập sai. Trả về true nếu đã quá số lần cho phép và kho vừa bị xoá.
Future<bool> countFailure(Vault v, Settings s) async {
  s.passwordFailed();
  if (!s.wipeAfterFailures || s.failures < Settings.wipeLimit) return false;
  await v.wipe();
  s.passwordAccepted();
  return true;
}

/// 75 giây thành `1:15`.
String formatWait(Duration d) {
  final s = (d.inMilliseconds / 1000).ceil();
  return '${s ~/ 60}:${'${s % 60}'.padLeft(2, '0')}';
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
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20), side: BorderSide(color: context.colors.outlineVariant)),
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
