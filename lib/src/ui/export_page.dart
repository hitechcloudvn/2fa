import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../data/activity.dart';
import '../data/backup.dart';
import '../data/print_sheet.dart';
import 'account_menu.dart';
import 'common.dart';
import 'service_icon.dart';

class ExportPage extends StatelessWidget {
  const ExportPage({super.key});

  Future<void> _save(BuildContext context, String name, Uint8List bytes, int count) async {
    final s = context.services, l = context.l10n;
    final ok = await s.vault.withoutAutoLock(() => s.device.saveFile(name, bytes));
    if (!ok) return;
    final encrypted = name.endsWith('.htc2fa');
    if (encrypted) s.settings.lastExport = DateTime.now().millisecondsSinceEpoch;
    await s.vault.record(encrypted ? Event.exported : Event.exportedPlain, count);
    if (context.mounted) context.toast(l.exported);
  }

  Future<void> _encrypted(BuildContext context) async {
    final s = context.services, l = context.l10n;
    // Người đặt mật khẩu cho tệp cũng là người mở được mọi khoá trong đó.
    if (!await reauthenticate(context) || !context.mounted) return;
    var password = s.backup.password;
    if (password == null || !await confirm(context, title: l.exportEncrypted, body: l.useBackupPassword, action: l.useIt)) {
      if (!context.mounted) return;
      password = await askPassword(context, title: l.exportEncrypted, body: l.exportPasswordBody, create: true);
    }
    if (password == null) return;
    final count = s.vault.accounts.length, bytes = await s.backup.encrypt(password);
    if (context.mounted) await _save(context, BackupService.fileName(DateTime.now()), bytes, count);
  }

  Future<void> _plain(BuildContext context, String name, String Function(List<Account>) build) async {
    final s = context.services, l = context.l10n;
    if (!await confirm(context, title: l.exportPlainTitle, body: l.exportPlainBody, action: l.exportAnyway, danger: true) ||
        !context.mounted ||
        !await reauthenticate(context) ||
        !context.mounted) {
      return;
    }
    final accounts = s.vault.accounts;
    await _save(context, name, utf8.encode(build(accounts)), accounts.length);
  }

  Future<void> _transfer(BuildContext context) async {
    if (await reauthenticate(context) && context.mounted) await context.push<void>(const TransferPage());
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, n = context.services.vault.accounts.length;
    if (n == 0) {
      return Scaffold(appBar: AppBar(title: Text(l.exportTitle)), body: Center(child: Text(l.nothingToExport)));
    }
    return Scaffold(
      appBar: AppBar(title: Text(l.exportTitle)),
      body: PageBody(children: [
        Section(title: l.recommended, children: [
          ListTile(
            leading: Icon(Icons.enhanced_encryption_outlined, color: context.colors.primary),
            title: Text(l.exportEncrypted),
            subtitle: Text(l.exportEncryptedBody),
            onTap: () => unawaited(_encrypted(context)),
          ),
        ]),
        Section(title: l.toOtherApps, footer: l.toOtherAppsFooter, children: [
          ListTile(
            leading: const Icon(Icons.qr_code_2),
            title: Text(l.transferQr),
            subtitle: Text(l.transferQrBody),
            onTap: () => unawaited(_transfer(context)),
          ),
          ListTile(
            leading: const Icon(Icons.data_object),
            title: Text(l.exportAegis),
            subtitle: Text(l.exportAegisBody),
            onTap: () => unawaited(_plain(context, 'aegis-export.json', exportAegis)),
          ),
          ListTile(
            leading: const Icon(Icons.notes),
            title: Text(l.exportUris),
            subtitle: Text(l.exportUrisBody),
            onTap: () => unawaited(_plain(context, 'otpauth.txt', exportUriList)),
          ),
          ListTile(
            leading: const Icon(Icons.print_outlined),
            title: Text(l.printSheet),
            subtitle: Text(l.printSheetBody),
            onTap: () => unawaited(_plain(
                context,
                'hitechcloud-2fa.html',
                (list) => buildPrintSheet(list,
                    title: l.printTitle(formatTime(context, DateTime.now())), warning: l.printWarning, recovery: l.recovery))),
          ),
        ]),
      ]),
    );
  }
}

/// Chuyển sang Google Authenticator hoặc ứng dụng tương thích bằng loạt mã QR.
class TransferPage extends StatefulWidget {
  const TransferPage({super.key, this.only});

  /// Chọn sẵn các tài khoản này. Null là chọn tất cả.
  final Set<String>? only;

  @override
  State<TransferPage> createState() => _TransferPageState();
}

class _TransferPageState extends State<TransferPage> {
  late final List<Account> _all = context.services.vault.accounts;
  late final Set<String> _selected = {for (final a in _all) if (canMigrateToGoogle(a) && (widget.only?.contains(a.id) ?? true)) a.id};
  List<String>? _codes;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, codes = _codes;
    if (codes == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l.transferQr)),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: _selected.isEmpty
                  ? null
                  : () {
                      setState(() => _codes = buildMigration([for (final a in _all) if (_selected.contains(a.id)) a]));
                      unawaited(context.services.vault.record(Event.exportedPlain, _selected.length));
                    },
              child: Text(l.createQr(_selected.length)),
            ),
          ),
        ),
        body: PageBody(children: [
          Section(footer: l.transferFooter, children: [
            for (final a in _all)
              CheckboxListTile(
                secondary: ServiceIcon(issuer: a.title, icon: a.icon, size: 38),
                title: Text(a.title.isEmpty ? l.unnamed : a.title),
                subtitle: Text(canMigrateToGoogle(a) ? a.name : l.notSupportedByGoogle),
                value: _selected.contains(a.id),
                onChanged: canMigrateToGoogle(a)
                    ? (v) => setState(() => v! ? _selected.add(a.id) : _selected.remove(a.id))
                    : null,
              ),
          ]),
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l.transferQr)),
      body: PageBody(children: [
        const SizedBox(height: 12),
        Center(child: QrBox(codes[_page], size: 320)),
        const SizedBox(height: 18),
        if (codes.length > 1)
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
                tooltip: l.previous, onPressed: _page == 0 ? null : () => setState(() => _page--), icon: const Icon(Icons.chevron_left)),
            Text(l.pageOf(_page + 1, codes.length), style: context.texts.titleMedium),
            IconButton(
                tooltip: l.next,
                onPressed: _page == codes.length - 1 ? null : () => setState(() => _page++),
                icon: const Icon(Icons.chevron_right)),
          ]),
        const SizedBox(height: 8),
        Text(l.transferHelp, textAlign: TextAlign.center),
        const SizedBox(height: 18),
        FilledButton(onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst), child: Text(l.done)),
      ]),
    );
  }
}
