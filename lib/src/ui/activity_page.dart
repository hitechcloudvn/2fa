import 'package:flutter/material.dart';

import '../data/activity.dart';
import 'common.dart';

class ActivityPage extends StatelessWidget {
  const ActivityPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, list = context.services.vault.activity;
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
      };
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.activity)),
      body: PageBody(children: [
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
