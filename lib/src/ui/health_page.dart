import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../platform/bridge.dart';
import 'common.dart';
import 'export_page.dart';
import 'settings_page.dart';
import 'sync_page.dart';

/// Soát các điểm dễ mất mã hoặc lộ mã, tính ngay trên máy.
class HealthPage extends StatelessWidget {
  const HealthPage({super.key});

  Future<void> _merge(BuildContext context, List<List<Account>> groups) async {
    final v = context.services.vault, l = context.l10n;
    if (!await confirm(context, title: l.mergeTwins, body: l.mergeTwinsBody, action: l.mergeTwins)) return;
    final merged = [for (final g in groups) mergeTwins(g)];
    await v.updateAll([for (final (keep, _) in merged) keep]);
    await v.moveToTrash([for (final (_, extra) in merged) ...extra]);
    if (context.mounted) context.toast(l.mergedTwins);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.services, l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.health)),
      body: ListenableBuilder(
        listenable: Listenable.merge([s.vault, s.settings, s.sync, s.backup.error]),
        builder: (context, _) {
          final h = AccountHealth.of(s.vault.accounts);
          final monthAgo = DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
          String names(Iterable<Account> list) => {for (final a in list) a.title}.take(6).join(', ');
          final synced = s.sync.enabled || s.settings.lastExport > monthAgo;
          final checks = <(bool, IconData, String, String, Widget?)>[
            (s.vault.hasLock, Icons.lock_outline, l.hLock, s.vault.hasLock ? l.hLockOk : l.hLockBad, const SettingsPage()),
            (
              s.backup.enabled && s.backup.error.value == null && s.settings.lastBackup > monthAgo,
              Icons.save_outlined,
              l.hBackup,
              !s.backup.enabled
                  ? l.hBackupBad
                  : s.backup.error.value != null
                  ? l.backupFailed(describeError(context, s.backup.error.value!))
                  : s.settings.lastBackup > monthAgo
                      ? l.lastBackup(formatTime(context, DateTime.fromMillisecondsSinceEpoch(s.settings.lastBackup)))
                      : l.hBackupOld,
              const SyncPage()
            ),
            (synced, Icons.devices_outlined, l.hCopy, synced ? l.hCopyOk : l.hCopyBad, s.sync.enabled ? const SyncPage() : const ExportPage()),
            if (Platform.isAndroid || isOhos)
              (s.settings.blockScreenshots, Icons.screenshot_outlined, l.hScreen, s.settings.blockScreenshots ? l.on : l.hScreenBad, const SettingsPage()),
            (h.weak.isEmpty, Icons.key_outlined, l.hWeak, h.weak.isEmpty ? l.hWeakOk : l.hWeakBad(h.weak.length, names(h.weak)), null),
            (
              h.duplicates.isEmpty,
              Icons.copy_all_outlined,
              l.hDup,
              h.duplicates.isEmpty ? l.hDupOk : l.hDupBad(names(h.duplicates.expand((g) => g))),
              null
            ),
          ];
          final passed = checks.where((c) => c.$1).length, todo = checks.length - passed;
          return PageBody(children: [
            _Score(passed / checks.length, todo),
            const SizedBox(height: 22),
            Section(children: [
              for (final (i, (ok, icon, title, body, page)) in checks.indexed) ...[
                if (i > 0) const Divider(indent: 56),
                ListTile(
                  leading: Icon(icon),
                  title: Text(title),
                  subtitle: Text(body),
                  trailing: Icon(ok ? Icons.check_circle : Icons.error_outline,
                      color: ok ? context.colors.primary : context.colors.error, semanticLabel: ok ? 'OK' : '!'),
                  onTap: ok || page == null ? null : () => context.push(page),
                ),
              ],
            ]),
            if (h.duplicates.isNotEmpty)
              Section(children: [
                ListTile(
                  leading: const Icon(Icons.merge),
                  title: Text(l.mergeTwins),
                  subtitle: Text(l.mergeTwinsBody),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => unawaited(_merge(context, h.duplicates)),
                ),
              ]),
            if (s.vault.accounts.isNotEmpty)
              Section(children: [
                ListTile(
                  leading: const Icon(Icons.vpn_key_outlined),
                  title: Text(l.hRecovery),
                  subtitle: Text(h.withoutRecovery.isEmpty ? l.hRecoveryOk : l.hRecoveryBad(h.withoutRecovery.length)),
                ),
              ]),
          ]);
        },
      ),
    );
  }
}

class _Score extends StatelessWidget {
  const _Score(this.value, this.todo);
  final double value;
  final int todo;

  @override
  Widget build(BuildContext context) {
    final c = context.colors, l = context.l10n, good = todo == 0;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(children: [
        TweenAnimationBuilder(
          tween: Tween(begin: 0.0, end: value),
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, v, child) => CustomPaint(
              painter: _Gauge(v, c.primary, c.surfaceContainerHigh), child: SizedBox.square(dimension: 132, child: child)),
          child: Icon(good ? Icons.verified_user_outlined : Icons.shield_outlined, size: 52, color: c.primary),
        ),
        const SizedBox(height: 18),
        Text(good ? l.healthGood : l.healthTodo(todo),
            textAlign: TextAlign.center, style: context.texts.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Text(good ? l.healthGoodBody : l.healthTodoBody,
              textAlign: TextAlign.center, style: TextStyle(color: c.onSurfaceVariant, height: 1.5)),
        ),
      ]),
    );
  }
}

class _Gauge extends CustomPainter {
  _Gauge(this.value, this.color, this.track);
  final double value;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(6);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(r, 0, 2 * pi, false, p);
    if (value > 0) canvas.drawArc(r, -pi / 2, 2 * pi * value, false, p..color = color);
  }

  @override
  bool shouldRepaint(_Gauge old) => old.value != value || old.color != color || old.track != track;
}
