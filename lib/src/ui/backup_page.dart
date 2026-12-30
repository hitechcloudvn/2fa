import 'dart:async';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../data/activity.dart';
import '../data/backup.dart';
import '../platform/bridge.dart';
import 'common.dart';
import 'export_page.dart';
import 'service_icon.dart';
import 'sync_page.dart';

/// Một dòng cài đặt chạm vào thì mở danh sách để chọn.
class ChoiceTile<T extends Object> extends StatelessWidget {
  const ChoiceTile({super.key, required this.icon, required this.title, this.help, required this.value, required this.choices, required this.onChanged});
  final IconData icon;
  final String title;
  final String? help;
  final T value;
  final Map<T, String> choices;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text([choices[value] ?? '$value', ?help].join('. ')),
        trailing: const Icon(Icons.expand_more),
        enabled: onChanged != null,
        onTap: () async {
          final v = await showDialog<T>(
            context: context,
            builder: (c) => SimpleDialog(title: Text(title), children: [
              RadioGroup<T>(
                groupValue: value,
                onChanged: (v) => Navigator.pop(c, v),
                child: Column(children: [for (final e in choices.entries) RadioListTile<T>(value: e.key, title: Text(e.value))]),
              ),
            ]),
          );
          if (v != null && v != value) onChanged!(v);
        },
      );
}

/// Lịch sao lưu, số bản giữ lại, thư mục thứ hai và các lời nhắc.
class BackupOptionsPage extends StatelessWidget {
  const BackupOptionsPage({super.key});

  Future<void> _pickSecond(BuildContext context) async {
    final s = context.services, l = context.l10n;
    // Ai mượn được máy đang mở mà trỏ sang USB của họ thì có bản sao để dò mật khẩu.
    if (!await reauthenticate(context) || !context.mounted) return;
    final path = await s.vault.withoutAutoLock(s.device.pickFolder);
    if (path == null || !context.mounted) return;
    if (path == s.backup.folder.path) return context.toast(l.bakSecondSame);
    s.settings.backupFolder2 = path;
    try {
      await s.backup.run();
      if (context.mounted && s.backup.secondError.value == null) context.toast(l.backedUp);
    } on Object catch (e) {
      if (context.mounted) context.toast(describeError(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.services, l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.bakOptions)),
      body: ListenableBuilder(
        listenable: Listenable.merge([s.settings, s.backup.secondError]),
        builder: (context, _) {
          final o = s.settings, second = o.backupFolder2, error = s.backup.secondError.value;
          final remind = {for (final d in const [30, 90, 180]) d: l.remDays(d), 0: l.never};
          return PageBody(children: [
            Section(children: [
              ChoiceTile(
                  icon: Icons.event_repeat_outlined,
                  title: l.bakSchedule,
                  value: o.backupDays,
                  choices: {0: l.bakOnChange, 1: l.bakDaily, 7: l.bakWeekly},
                  onChanged: s.backup.setSchedule),
              ChoiceTile(
                  icon: Icons.inventory_2_outlined,
                  title: l.bakKeep,
                  help: l.bakKeepHelp,
                  value: o.backupKeep,
                  choices: {for (final n in const [5, 10, 30, 60]) n: '$n'},
                  onChanged: (n) => o.backupKeep = n),
              if (isDesktop)
                ListTile(
                  leading: const Icon(Icons.usb),
                  title: Text(l.bakSecond),
                  subtitle: Text([
                    second ?? l.bakSecondNone,
                    if (second != null && error != null) l.backupFailed(describeError(context, error)),
                    if (second != null && error == null && o.lastBackup2 > 0) l.lastBackup(formatTime(context, DateTime.fromMillisecondsSinceEpoch(o.lastBackup2))),
                  ].join('\n')),
                  trailing: second == null ? null : IconButton(tooltip: l.remove, icon: const Icon(Icons.close), onPressed: () => o.backupFolder2 = null),
                  onTap: () => unawaited(_pickSecond(context)),
                ),
            ]),
            Section(footer: l.remHelp, children: [
              ChoiceTile(icon: Icons.outbox_outlined, title: l.remCopyEvery, value: o.copyRemind, choices: remind, onChanged: (d) => o.copyRemind = d),
              ChoiceTile(icon: Icons.psychology_alt_outlined, title: l.remPassEvery, value: o.passwordRemind, choices: remind, onChanged: (d) => o.passwordRemind = d),
              ListTile(leading: const Icon(Icons.password), title: Text(l.remPassTry), subtitle: Text(l.remPassBody), onTap: () => unawaited(tryBackupPassword(context))),
            ]),
          ]);
        },
      ),
    );
  }
}

/// Hỏi thử mật khẩu sao lưu. Chỉ cho sai vài lần, để người mượn máy không ngồi dò được.
Future<void> tryBackupPassword(BuildContext context) async {
  final s = context.services, l = context.l10n;
  var wrong = 0;
  final typed = await askPassword(context, title: l.remPassTitle, body: l.remPassBody, check: (p) async {
    if (wrong >= 5) return l.remPassForgot;
    if (p == s.backup.password) return null;
    return ++wrong >= 5 ? l.remPassForgot : l.wrongPassword;
  });
  if (typed != null) {
    s.backup.remembered();
    if (context.mounted) context.toast(l.remPassOk);
  } else if (wrong > 0 && context.mounted) {
    context.toast(l.remPassForgot, action: SnackBarAction(label: l.changeBackupPassword, onPressed: () => unawaited(changeBackupPassword(context))));
  }
}

/// Lời nhắc ở đầu danh sách mã. Không có gì để nhắc thì không chiếm chỗ.
class ReminderCard extends StatelessWidget {
  const ReminderCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.services, l = context.l10n, c = context.colors;
    return ListenableBuilder(
      listenable: Listenable.merge([s.settings, s.vault]),
      builder: (context, _) {
        final what = s.backup.reminder;
        if (what == null) return const SizedBox();
        final copy = what == Reminder.copy;
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
          decoration: BoxDecoration(
              color: Color.alphaBlend(c.primary.withValues(alpha: .08), c.surfaceContainerLow),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: c.primary.withValues(alpha: .22))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(copy ? l.remCopyTitle : l.remPassTitle, style: context.texts.titleSmall?.copyWith(color: c.onSurface, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(copy ? l.remCopyBody : l.remPassBody, style: context.texts.bodySmall?.copyWith(color: c.onSurfaceVariant)),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(children: [
                TextButton(onPressed: s.backup.snooze, child: Text(l.later)),
                TextButton(
                    onPressed: () => copy ? context.push(const ExportPage()) : unawaited(tryBackupPassword(context)),
                    child: Text(copy ? l.exportTitle : l.remPassTry)),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

/// Mở bản sao lưu bằng mật khẩu đang dùng. Trả về false nếu tệp có từ trước khi đổi mật khẩu.
Future<bool> openBackup(BuildContext context, Uint8List bytes) async {
  final password = context.services.backup.password;
  if (password == null) return false;
  final List<Account> accounts;
  try {
    (accounts, _) = await BackupEnvelope.decrypt(bytes, password);
  } on WrongPasswordException {
    return false;
  } on Object catch (e) {
    if (context.mounted) context.toast(describeError(context, e));
    return true;
  }
  // Tài khoản ẩn chỉ hiện ra sau khi xác nhận, ở đây cũng vậy.
  if (!context.mounted || (accounts.any((a) => a.hidden) && !await reauthenticate(context))) return true;
  if (context.mounted) await context.push<void>(ComparePage(accounts));
  return true;
}

/// Xem bên trong một bản sao lưu, so với dữ liệu đang dùng, rồi khôi phục riêng những mục được chọn.
class ComparePage extends StatefulWidget {
  const ComparePage(this.backup, {super.key});
  final List<Account> backup;

  @override
  State<ComparePage> createState() => _ComparePageState();
}

class _ComparePageState extends State<ComparePage> {
  late final List<BackupEntry> _entries = compareBackup(context.services.vault.everything, widget.backup);
  late final Set<BackupEntry> _chosen = {for (final e in _entries) if (e.suggested) e};
  bool _busy = false;

  Future<void> _restore() async {
    final v = context.services.vault, l = context.l10n, n = _chosen.length;
    setState(() => _busy = true);
    try {
      await v.restore([for (final e in _entries) if (_chosen.contains(e)) e.chosen]);
      await v.record(Event.restored, n);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      return context.toast(describeError(context, e));
    }
    if (!mounted) return;
    context.toast(l.restored(n));
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  /// Ví dụ: "Khác: Dịch vụ, Nhãn".
  String? _changes(BackupEntry e) {
    if (e.changes.isEmpty) return null;
    final l = context.l10n;
    return l.cmpChanged({
      for (final k in e.changes)
        switch (k) {
          'issuer' => l.issuer,
          'name' => l.accountName,
          'secret' => l.secret,
          'tags' => l.tags,
          'note' => l.note,
          'recovery' => l.recovery,
          'icon' => l.changeIcon,
          'pinned' => l.pin,
          'hidden' => l.hide,
          _ => l.advanced,
        }
    }.join(', '));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final groups = {
      BackupDiff.missing: l.cmpMissing,
      BackupDiff.trashed: l.cmpTrashed,
      BackupDiff.newer: l.cmpNewer,
      BackupDiff.older: l.cmpOlder,
      BackupDiff.twin: l.cmpTwin,
    };
    final same = [for (final e in _entries) if (e.diff == BackupDiff.same) e];
    Widget row(BackupEntry e, {bool pick = true}) {
      final a = e.backup;
      final icon = ServiceIcon(issuer: a.title, icon: a.icon, size: 38);
      final title = Text(a.title.isEmpty ? l.unnamed : a.title, maxLines: 1, overflow: TextOverflow.ellipsis);
      final sub = [if (a.name.isNotEmpty) a.name, ?_changes(e)].join('\n');
      return pick
          ? CheckboxListTile(
              secondary: icon,
              title: title,
              subtitle: sub.isEmpty ? null : Text(sub),
              value: _chosen.contains(e),
              onChanged: (v) => setState(() => v! ? _chosen.add(e) : _chosen.remove(e)))
          : ListTile(leading: icon, title: title, subtitle: sub.isEmpty ? null : Text(sub));
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.cmpTitle)),
      bottomNavigationBar: same.length == _entries.length
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(onPressed: _chosen.isEmpty || _busy ? null : _restore, child: Text(l.cmpRestore(_chosen.length))),
              ),
            ),
      body: PageBody(children: [
        Section(footer: same.length == _entries.length ? null : l.cmpHelp, children: [
          ListTile(
              leading: Icon(Icons.verified_outlined, color: context.colors.primary),
              title: Text(l.cmpOk(_entries.length)),
              subtitle: same.length == _entries.length ? Text(l.cmpSame) : null),
        ]),
        for (final MapEntry(key: diff, value: title) in groups.entries)
          if ([for (final e in _entries) if (e.diff == diff) e] case final list when list.isNotEmpty)
            Section(title: '$title (${list.length})', children: [for (final e in list) row(e)]),
        if (same.isNotEmpty)
          Section(children: [
            ExpansionTile(
                shape: const Border(),
                title: Text('${l.cmpEqual} (${same.length})'),
                children: [for (final e in same) row(e, pick: false)]),
          ]),
      ]),
    );
  }
}
