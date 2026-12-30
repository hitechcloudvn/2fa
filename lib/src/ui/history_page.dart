import 'dart:async';
import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/activity.dart';
import '../data/backup.dart';
import 'common.dart';
import 'import_page.dart';

/// Các bản sao lưu tự động trên máy, để quay lại một ngày trước đó.
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late final Future<List<(File, int)>> _files = _load();

  Future<List<(File, int)>> _load() async {
    final folder = context.services.backup.folder;
    return [for (final f in await BackupService.list(folder)) (f, await f.length())];
  }

  Future<void> _restore(File f) async {
    final s = context.services, l = context.l10n, password = s.backup.password;
    final bytes = await f.readAsBytes();
    if (!mounted) return;
    if (password != null) {
      try {
        final (accounts, _) = await BackupEnvelope.decrypt(bytes, password);
        if (!mounted || !await confirm(context, title: l.restoreTitle, body: l.restoreBody(accounts.length), action: l.restore)) return;
        await s.vault.restore(accounts);
        await s.vault.record(Event.restored, accounts.length);
        if (!mounted) return;
        context.toast(l.restored(accounts.length));
        Navigator.of(context).popUntil((r) => r.isFirst);
        return;
      } on WrongPasswordException {
        // Bản này có từ trước khi đổi mật khẩu sao lưu: hỏi mật khẩu cũ.
      }
    }
    if (mounted) await importFile(context, bytes);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, day = DateFormat.yMMMMEEEEd(Localizations.localeOf(context).toString());
    return Scaffold(
      appBar: AppBar(title: Text(l.history)),
      body: FutureBuilder(
        future: _files,
        builder: (context, snapshot) {
          final files = snapshot.data;
          if (files == null) return const SizedBox();
          return PageBody(children: [
            Section(footer: l.historyHelp, children: [
              if (files.isEmpty) ListTile(leading: const Icon(Icons.history_toggle_off), title: Text(l.historyEmpty)),
              for (final (i, (f, size)) in files.indexed) ...[
                if (i > 0) const Divider(indent: 56),
                ListTile(
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: Text(day.format(BackupService.dateOf(f))),
                  subtitle: Text(l.sizeKb((size / 1024).ceil())),
                  trailing: const Icon(Icons.restore),
                  onTap: () => unawaited(_restore(f)),
                ),
              ],
            ]),
          ]);
        },
      ),
    );
  }
}
