import 'dart:async';

import 'package:flutter/material.dart';

import '../data/activity.dart';
import 'backup_page.dart';
import 'common.dart';
import 'sync_page.dart';

/// Khi nào đồng bộ, máy chủ nào, và những lần gần đây ra sao.
class SyncDetailsPage extends StatefulWidget {
  const SyncDetailsPage({super.key});

  @override
  State<SyncDetailsPage> createState() => _SyncDetailsPageState();
}

class _SyncDetailsPageState extends State<SyncDetailsPage> {
  bool _busy = false;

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

  @override
  Widget build(BuildContext context) {
    final s = context.services, sync = s.sync, l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.synDetails),
        bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(3), child: LinearProgressIndicator()) : null,
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([s.vault, sync]),
        builder: (context, _) {
          final c = sync.config, log = sync.log;
          if (c == null) return const SizedBox();
          final provider = c['provider']! as String;
          final (icon, name) = syncProvider(context, provider);
          final server = provider == 'webdav' || provider == 's3';
          final place = switch (provider) {
            'webdav' => '${c['url']}\n${c['user']}',
            's3' => '${c['endpoint']}\n${[c['bucket'], if ('${c['prefix'] ?? ''}'.isNotEmpty) c['prefix']].join('/')}',
            'folder' => '${c['path']}',
            'relay' => Uri.tryParse('${c['url']}')?.host ?? '',
            _ => '',
          };
          return PageBody(children: [
            Section(children: [
              ListTile(leading: Icon(icon, color: context.colors.primary), title: Text(name), subtitle: place.isEmpty ? null : Text(place)),
              if (server) ...[
                ListTile(
                    leading: const Icon(Icons.network_check),
                    title: Text(l.synTest),
                    enabled: !_busy,
                    onTap: () => _guard(() async {
                          await sync.test(c);
                          if (context.mounted) context.toast(l.synTestOk);
                        })),
                ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: Text(l.synEdit),
                    enabled: !_busy,
                    onTap: () => _guard(() async {
                          if (!await reauthenticate(context) || !context.mounted) return;
                          final next = await askServer(context, provider, initial: c);
                          if (next == null || !context.mounted) return;
                          if (await connectSync(context, next, s.backup.password!) && context.mounted) {
                            await s.vault.record(Event.syncEdited, name);
                            if (context.mounted) context.toast(l.saved);
                          }
                        })),
              ],
            ]),
            // Máy đang làm trạm thì các máy khác dựa vào nó, dừng hay giãn ra chỉ gây khó hiểu.
            if (provider != 'hub')
              Section(children: [
                SwitchListTile(
                    title: Text(l.synPause),
                    subtitle: Text(l.synPauseBody),
                    value: sync.paused,
                    onChanged: (v) => _guard(() => sync.setOptions(paused: v))),
                ChoiceTile<int>(
                    icon: Icons.schedule,
                    title: l.synWhen,
                    value: sync.every,
                    choices: <int, String>{0: l.bakOnChange, 15: l.minutes(15), for (final h in const [1, 6, 24]) h * 60: l.synHours(h)},
                    onChanged: sync.paused ? null : (m) => _guard(() => sync.setOptions(every: m))),
              ]),
            Section(title: l.synLog, children: [
              if (log.isEmpty) ListTile(leading: const Icon(Icons.history_toggle_off), title: Text(l.activityEmpty)),
              for (final e in log)
                ListTile(
                  dense: true,
                  leading: e.error == null
                      ? Icon(e.pulled || e.pushed ? Icons.sync_alt : Icons.check, color: context.colors.primary)
                      : Icon(Icons.error_outline, color: context.colors.error),
                  title: Text(e.error ?? (e.pulled || e.pushed ? [if (e.pulled) l.synIn, if (e.pushed) l.synOut].join(', ') : l.synNone)),
                  subtitle: Text([formatTime(context, e.time), if (e.times > 1) '×${e.times}'].join(' · ')),
                ),
            ]),
          ]);
        },
      ),
    );
  }
}
