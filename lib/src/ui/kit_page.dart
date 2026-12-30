import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../data/activity.dart';
import '../data/print_sheet.dart';
import '../platform/bridge.dart';
import 'common.dart';
import 'sync_page.dart';

/// Phiếu in ra giấy: người nhà hoặc chính bạn cần làm gì để lấy lại mã khi mất máy.
class KitPage extends StatefulWidget {
  const KitPage({super.key});

  @override
  State<KitPage> createState() => _KitPageState();
}

class _KitPageState extends State<KitPage> {
  bool _services = true, _places = true, _password = false;

  Future<void> _togglePassword(bool on) async {
    final l = context.l10n;
    if (on) {
      if (!await confirm(context, title: l.kitPassword, body: l.kitPasswordBody, action: l.kitPassword, danger: true) || !mounted) return;
      if (!await reauthenticate(context)) return;
    }
    if (mounted) setState(() => _password = on);
  }

  Future<void> _save() async {
    final s = context.services, l = context.l10n, c = s.sync.config;
    final html = buildKit(
      title: l.kitTitle,
      date: formatTime(context, DateTime.now()),
      warning: _password ? l.kitPasswordBody : null,
      steps: (l.kitHow, [l.kitStep1, l.kitStep2(l.restoreFromFile), l.kitStep3, l.kitStep4]),
      places: (
        l.kitPlaces,
        [
          if (_places && c != null)
            [syncProvider(context, c['provider']! as String).$2, for (final k in const ['url', 'endpoint', 'bucket', 'user', 'path']) if (c['provider'] != 'relay') ?c[k] as String?].join(' · '),
          // Trên điện thoại, đường dẫn này nằm trong vùng riêng của ứng dụng, ghi ra cũng không ai mở được.
          if (_places && isDesktop) ...[s.backup.folder.path, ?s.settings.backupFolder2],
        ]
      ),
      password: (l.kitWrite, _password ? s.backup.password : null),
      services: (l.kitServices, [if (_services) for (final a in s.vault.accounts) if (!a.hidden) a.title]),
      note: l.note,
    );
    if (!await s.vault.withoutAutoLock(() => s.device.saveFile('hitechcloud-2fa-kit.html', utf8.encode(html)))) return;
    await s.vault.record(Event.kit, _password ? l.kitPassword : null);
    if (mounted) context.toast(l.exported);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, s = context.services;
    return Scaffold(
      appBar: AppBar(title: Text(l.kitTitle)),
      body: PageBody(children: [
        Padding(padding: const EdgeInsets.fromLTRB(6, 0, 6, 16), child: Text(l.kitHelp)),
        Section(children: [
          SwitchListTile(title: Text(l.kitServices), subtitle: Text(l.kitServicesBody), value: _services, onChanged: (v) => setState(() => _services = v)),
          SwitchListTile(title: Text(l.kitPlaces), value: _places, onChanged: (v) => setState(() => _places = v)),
          if (s.backup.enabled)
            SwitchListTile(title: Text(l.kitPassword), subtitle: Text(l.kitPasswordBody), value: _password, onChanged: (v) => unawaited(_togglePassword(v))),
        ]),
        FilledButton.icon(onPressed: _save, icon: const Icon(Icons.print_outlined), label: Text(l.kitSave)),
      ]),
    );
  }
}
