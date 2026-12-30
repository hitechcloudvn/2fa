import 'dart:async';
import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

import '../data/activity.dart';
import '../data/backup.dart';
import 'backup_page.dart';
import 'common.dart';
import 'import_page.dart';

/// Các bản sao lưu tự động trên máy: xem bên trong, thử mở, chép ra ngoài, hoặc quay lại một ngày trước đó.
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late final Future<List<(File, int)>> _files = _load();

  /// Kết quả thử mở từng tệp.
  final _checked = <String, bool>{};
  bool _busy = false;

  Future<List<(File, int)>> _load() async {
    final folder = context.services.backup.folder;
    return [for (final f in await BackupService.list(folder)) (f, await f.length())];
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on Object catch (e) {
      if (mounted) context.toast(describeError(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(File f) => _guard(() async {
        final bytes = await f.readAsBytes();
        if (!mounted || await openBackup(context, bytes)) return;
        // Bản này có từ trước khi đổi mật khẩu sao lưu: hỏi mật khẩu cũ.
        if (mounted) await importFile(context, bytes);
      });

  Future<void> _pick() => _guard(() async {
        final s = context.services, bytes = await s.vault.withoutAutoLock(() => s.device.pickFile());
        if (bytes == null || !mounted) return;
        await importFile(context, bytes);
      });

  Future<void> _checkAll(List<File> files) => _guard(() async {
        final password = context.services.backup.password!;
        for (final f in files) {
          bool ok;
          try {
            await BackupEnvelope.decrypt(await f.readAsBytes(), password);
            ok = true;
          } on Object {
            ok = false;
          }
          if (!mounted) return;
          setState(() => _checked[f.path] = ok);
        }
      });

  Future<void> _copy(File f) => _guard(() async {
        final s = context.services, l = context.l10n, name = p.basename(f.path), bytes = await f.readAsBytes();
        if (!await s.vault.withoutAutoLock(() => s.device.saveFile(name, bytes))) return;
        // Chép một bản cũ ra ngoài không có nghĩa là dữ liệu hôm nay đã có bản sao.
        if (DateTime.now().difference(BackupService.dateOf(f)) < const Duration(days: 2)) s.settings.lastExport = DateTime.now().millisecondsSinceEpoch;
        await s.vault.record(Event.exported, s.backup.countOf(name) ?? 0);
        if (mounted) context.toast(l.exported);
      });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, day = DateFormat.yMMMMEEEEd(Localizations.localeOf(context).toString()), backup = context.services.backup;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.history),
        bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(3), child: LinearProgressIndicator()) : null,
      ),
      body: FutureBuilder(
        future: _files,
        builder: (context, snapshot) {
          final files = snapshot.data;
          if (files == null) return const SizedBox();
          return PageBody(children: [
            Section(children: [
              ListTile(
                  leading: const Icon(Icons.fact_check_outlined), title: Text(l.histFile), subtitle: Text(l.histFileBody), enabled: !_busy, onTap: _pick),
              if (files.isNotEmpty && backup.enabled)
                ListTile(
                    leading: const Icon(Icons.verified_outlined),
                    title: Text(l.histAll),
                    enabled: !_busy,
                    onTap: () => _checkAll([for (final (f, _) in files) f])),
            ]),
            Section(footer: l.histHelp, children: [
              if (files.isEmpty) ListTile(leading: const Icon(Icons.history_toggle_off), title: Text(l.historyEmpty)),
              for (final (i, (f, size)) in files.indexed) ...[
                if (i > 0) const Divider(indent: 56),
                ListTile(
                  leading: switch (_checked[f.path]) {
                    null => const Icon(Icons.calendar_today_outlined),
                    true => Icon(Icons.check_circle_outline, color: context.colors.primary),
                    false => Icon(Icons.error_outline, color: context.colors.error),
                  },
                  title: Text(day.format(BackupService.dateOf(f))),
                  subtitle: Text([
                    [if (backup.countOf(p.basename(f.path)) case final n?) l.accountCount(n), l.sizeKb((size / 1024).ceil())].join(' · '),
                    if (_checked[f.path] case final ok?) ok ? l.histGood : l.histBad,
                  ].join('\n')),
                  trailing: IconButton(tooltip: l.histCopy, icon: const Icon(Icons.save_alt), onPressed: _busy ? null : () => _copy(f)),
                  enabled: !_busy,
                  onTap: () => unawaited(_open(f)),
                ),
              ],
            ]),
          ]);
        },
      ),
    );
  }
}
