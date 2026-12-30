import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../data/activity.dart';
import 'common.dart';

class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key});

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

const _lock = {Event.failedUnlock, Event.lockChanged, Event.backupPassword};
const _out = {Event.exported, Event.exportedPlain, Event.qrShown, Event.sharesMade, Event.lent, Event.kit};
const _data = {Event.imported, Event.restored, Event.deleted};

class _ActivityPageState extends State<ActivityPage> {
  /// Null là tất cả.
  Set<Event>? _only;

  Future<void> _save(List<(DateTime, Event, String)> rows) async {
    final s = context.services;
    // Tệp CSV không mã hoá và có tên tài khoản.
    if (!await reauthenticate(context)) return;
    final ok = await s.vault.withoutAutoLock(() => s.device.saveFile('hitechcloud-2fa-log.csv', utf8.encode('\uFEFF${Activity.toTable(rows)}')));
    if (ok && mounted) context.toast(context.l10n.exported);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, all = context.services.vault.activity, only = _only;
    final list = [for (final e in all) if (only?.contains(e.$2) ?? true) e];
    final rest = Event.values.toSet().difference({..._lock, ..._out, ..._data});
    (IconData, String) describe(Event e, String d) {
      final n = int.tryParse(d) ?? 0;
      return switch (e) {
        Event.failedUnlock => (Icons.gpp_maybe_outlined, l.evFailedUnlock(n)),
        Event.lockChanged => (Icons.lock_outline, l.evLockChanged),
        Event.exported => (Icons.enhanced_encryption_outlined, l.evExported(n)),
        Event.exportedPlain => (Icons.no_encryption_outlined, l.evExportedPlain(n)),
        Event.qrShown => (Icons.qr_code_2, l.evQrShown(d)),
        Event.imported => (Icons.file_download_outlined, l.evImported(n)),
        Event.restored => (Icons.restore, l.evRestored(n)),
        Event.deleted => (Icons.delete_forever_outlined, l.evDeleted(n)),
        Event.syncOn => (Icons.cloud_done_outlined, l.evSyncOn(d)),
        Event.syncOff => (Icons.cloud_off_outlined, l.evSyncOff),
        Event.backupPassword => (Icons.key_outlined, l.evBackupPassword),
        Event.paired => (Icons.devices_outlined, l.evPaired(d)),
        Event.sharesMade => (Icons.extension_outlined, l.evSharesMade(d)),
        Event.browser => (Icons.extension_outlined, l.evBrowser(d)),
        Event.lent => (Icons.schedule_send_outlined, l.evLent(d)),
        Event.syncEdited => (Icons.dns_outlined, l.evSyncEdited(d)),
        Event.kit => (Icons.medical_information_outlined, d.isEmpty ? l.evKit : '${l.evKit}. $d'),
      };
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.activity), actions: [
        if (list.isNotEmpty)
          IconButton(
              tooltip: l.actSave,
              icon: const Icon(Icons.save_alt),
              onPressed: () => unawaited(_save([for (final (t, e, d) in list) (t, e, describe(e, d).$2)]))),
      ]),
      body: PageBody(children: [
        if (all.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(spacing: 8, children: [
              for (final (label, set) in [(l.all, null), (l.actLock, _lock), (l.actOut, _out), (l.actData, _data), (l.actDevices, rest)])
                if (set == null || all.any((e) => set.contains(e.$2)))
                  ChoiceChip(
                      label: Text(label),
                      showCheckmark: false,
                      selected: set == null ? only == null : only != null && only.containsAll(set),
                      onSelected: (_) => setState(() => _only = set)),
            ]),
          ),
        Section(footer: l.activityHelp, children: [
          if (list.isEmpty) ListTile(leading: const Icon(Icons.history_toggle_off), title: Text(l.activityEmpty)),
          for (final (i, (time, event, detail)) in list.indexed) ...[
            if (i > 0) const Divider(indent: 56),
            if (describe(event, detail) case (final icon, final text))
              ListTile(
                leading: Icon(icon,
                    color: event == Event.failedUnlock || event == Event.exportedPlain ? context.colors.error : null),
                title: Text(text),
                subtitle: Text(formatTime(context, time)),
              ),
          ],
        ]),
      ]),
    );
  }
}
