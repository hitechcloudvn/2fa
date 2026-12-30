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

class ExportPage extends StatefulWidget {
  const ExportPage({super.key});

  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  /// Các tài khoản được chọn để xuất. Null là tất cả.
  Set<String>? _only;

  List<Account> get _accounts => [for (final a in context.services.vault.accounts) if (_only?.contains(a.id) ?? true) a];

  Future<void> _pick() async {
    final s = context.services;
    // Danh sách có cả tài khoản ẩn.
    if (s.vault.accounts.any((a) => a.hidden) && !await reauthenticate(context) || !mounted) return;
    final ids = await context.push<Set<String>>(PickPage(_only));
    if (ids != null && mounted) setState(() => _only = ids.length == s.vault.accounts.length ? null : ids);
  }

  Future<void> _save(String name, Uint8List bytes, int count, {required bool locked, bool own = false}) async {
    final s = context.services, l = context.l10n;
    final ok = await s.vault.withoutAutoLock(() => s.device.saveFile(name, bytes));
    if (!ok) return;
    // Bản chỉ có vài tài khoản, hoặc tệp cho ứng dụng khác, không thay được bản sao đầy đủ.
    if (own && _only == null) s.settings.lastExport = DateTime.now().millisecondsSinceEpoch;
    await s.vault.record(locked ? Event.exported : Event.exportedPlain, count);
    if (mounted) context.toast(l.exported);
  }

  Future<void> _encrypted() async {
    final s = context.services, l = context.l10n;
    // Người đặt mật khẩu cho tệp cũng là người mở được mọi khoá trong đó.
    if (!await reauthenticate(context) || !mounted) return;
    var password = s.backup.password;
    if (password == null || !await confirm(context, title: l.exportEncrypted, body: l.useBackupPassword, action: l.useIt)) {
      if (!mounted) return;
      password = await askPassword(context, title: l.exportEncrypted, body: l.exportPasswordBody, create: true);
    }
    if (password == null || !mounted) return;
    final list = _accounts, bytes = await s.backup.encrypt(password, only: list);
    if (mounted) await _save(BackupService.fileName(DateTime.now()), bytes, list.length, locked: true, own: true);
  }

  Future<void> _plain(String name, Uint8List Function(List<Account>) build) async {
    final l = context.l10n;
    if (!await confirm(context, title: l.exportPlainTitle, body: l.exportPlainBody, action: l.exportAnyway, danger: true) ||
        !mounted ||
        !await reauthenticate(context) ||
        !mounted) {
      return;
    }
    final list = _accounts;
    await _save(name, build(list), list.length, locked: false);
  }

  Future<void> _to(ExportTarget target) async {
    final l = context.l10n;
    final (fit, left) = target.split(_accounts);
    if (fit.isEmpty) return context.toast(l.expNone(target.label));
    if (left.isNotEmpty &&
        !await confirm(context,
            title: l.expLeft(target.label, left.length),
            body: l.expLeftBody([for (final a in left.take(20)) a.title, if (left.length > 20) '…'].join(', ')),
            action: l.expRest)) {
      return;
    }
    if (!mounted) return;
    if (!target.locks) return _plain(target.fileName(), (_) => buildPlainExport(target, fit));
    final lock = await showDialog<bool>(
      context: context,
      builder: (c) => SimpleDialog(title: Text(l.expFor(target.label)), children: [
        ListTile(
            leading: Icon(Icons.lock_outline, color: c.colors.primary),
            title: Text(l.expLocked),
            subtitle: Text(l.expLockedBody(target.label)),
            onTap: () => Navigator.pop(c, true)),
        ListTile(leading: const Icon(Icons.lock_open), title: Text(l.expOpen), onTap: () => Navigator.pop(c, false)),
      ]),
    );
    if (lock == null || !mounted) return;
    if (!lock) return _plain(target.fileName(), (_) => buildPlainExport(target, fit));
    if (!await reauthenticate(context) || !mounted) return;
    final password = await askPassword(context, title: l.expFor(target.label), body: l.exportPasswordBody, create: true);
    if (password == null || !mounted) return;
    final bytes = await buildExport(target, fit, password: password);
    if (mounted) await _save(target.fileName(locked: true), bytes, fit.length, locked: true);
  }

  Future<void> _transfer() async {
    if (await reauthenticate(context) && mounted) await context.push<void>(TransferPage(only: _only));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, n = context.services.vault.accounts.length, count = _accounts.length;
    if (n == 0) {
      return Scaffold(appBar: AppBar(title: Text(l.exportTitle)), body: Center(child: Text(l.nothingToExport)));
    }
    return Scaffold(
      appBar: AppBar(title: Text(l.exportTitle)),
      body: PageBody(children: [
        Section(children: [
          ListTile(
            leading: const Icon(Icons.checklist),
            title: Text(l.expWhich),
            subtitle: Text('$count/$n'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => unawaited(_pick()),
          ),
        ]),
        Section(title: l.recommended, children: [
          ListTile(
            leading: Icon(Icons.enhanced_encryption_outlined, color: context.colors.primary),
            title: Text(l.exportEncrypted),
            subtitle: Text(l.exportEncryptedBody),
            onTap: () => unawaited(_encrypted()),
          ),
        ]),
        Section(title: l.expApps, footer: l.expAppsHelp, children: [
          for (final t in ExportTarget.values)
            if (t.locks)
              ListTile(
                leading: ServiceIcon(issuer: t.label, icon: t == ExportTarget.bitwarden ? 'bitwarden' : 'letter', size: 32),
                title: Text(t.label),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => unawaited(_to(t)),
              ),
        ]),
        Section(title: l.toOtherApps, footer: l.toOtherAppsFooter, children: [
          ListTile(
            leading: const Icon(Icons.qr_code_2),
            title: Text(l.transferQr),
            subtitle: Text(l.transferQrBody),
            onTap: () => unawaited(_transfer()),
          ),
          ListTile(
            leading: const Icon(Icons.table_chart_outlined),
            title: Text(l.expCsv),
            subtitle: Text(l.expCsvBody),
            onTap: () => unawaited(_to(ExportTarget.csv)),
          ),
          ListTile(
            leading: const Icon(Icons.notes),
            title: Text(l.exportUris),
            subtitle: Text(l.exportUrisBody),
            onTap: () => unawaited(_to(ExportTarget.uris)),
          ),
          ListTile(
            leading: const Icon(Icons.folder_zip_outlined),
            title: Text(l.expQr),
            subtitle: Text(l.expQrBody),
            onTap: () => unawaited(_plain('hitechcloud-2fa-qr.zip', buildQrZip)),
          ),
          ListTile(
            leading: const Icon(Icons.print_outlined),
            title: Text(l.printSheet),
            subtitle: Text(l.printSheetBody),
            onTap: () => unawaited(_plain(
                'hitechcloud-2fa.html',
                (list) => utf8.encode(buildPrintSheet(list,
                    title: l.printTitle(formatTime(context, DateTime.now())), warning: l.printWarning, recovery: l.recovery)))),
          ),
        ]),
      ]),
    );
  }
}

/// Chọn tài khoản cần xuất, từng cái hoặc theo nhãn. Trả về mã định danh, null khi quay lại mà không chốt.
class PickPage extends StatefulWidget {
  const PickPage(this.initial, {super.key});
  final Set<String>? initial;

  @override
  State<PickPage> createState() => _PickPageState();
}

class _PickPageState extends State<PickPage> {
  late final List<Account> _all = context.services.vault.accounts;
  late final Set<String> _ids = {for (final a in _all) if (widget.initial?.contains(a.id) ?? true) a.id};

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, tags = {for (final a in _all) ...a.tags}.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: Text(l.expWhich)),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(onPressed: _ids.isEmpty ? null : () => Navigator.pop(context, _ids), child: Text(l.selectedCount(_ids.length))),
        ),
      ),
      body: PageBody(children: [
        if (tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(spacing: 8, children: [
              for (final t in tags)
                if ({for (final a in _all) if (a.tags.contains(t)) a.id} case final ids)
                  FilterChip(
                      label: Text(t),
                      selected: _ids.containsAll(ids),
                      onSelected: (on) => setState(() => on ? _ids.addAll(ids) : _ids.removeAll(ids))),
            ]),
          ),
        Section(children: [
          CheckboxListTile(
            title: Text(l.selectAll),
            tristate: true,
            value: _ids.length == _all.length ? true : (_ids.isEmpty ? false : null),
            onChanged: (_) => setState(() => _ids.length == _all.length ? _ids.clear() : _ids.addAll([for (final a in _all) a.id])),
          ),
          const Divider(height: 1),
          for (final a in _all)
            CheckboxListTile(
              secondary: ServiceIcon(issuer: a.title, icon: a.icon, size: 38),
              title: Text(a.title.isEmpty ? l.unnamed : a.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: a.name.isEmpty ? null : Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              value: _ids.contains(a.id),
              onChanged: (v) => setState(() => v! ? _ids.add(a.id) : _ids.remove(a.id)),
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
