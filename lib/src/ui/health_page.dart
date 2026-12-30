import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../data/vault.dart';
import '../platform/bridge.dart';
import 'account_menu.dart';
import 'common.dart';
import 'export_page.dart';
import 'recovery_page.dart';
import 'service_icon.dart';
import 'settings_page.dart';
import 'sync_page.dart';

/// Những mục người dùng đã xem và chọn bỏ qua, ghi dạng `loại:mã tài khoản`. Chỉ ở máy này.
extension IgnoredIssues on Vault {
  static const _key = 'healthIgnored';
  Set<String> get ignoredIssues => {...(localValue(_key) as List? ?? const []).whereType<String>()};
  Future<void> ignoreIssue(String kind, Account a) => setLocal(_key, {...ignoredIssues, '$kind:${a.id}'}.toList());
  Future<void> restoreIssues() => setLocal(_key, null);
}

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
          // Tài khoản ẩn không được lộ ra ở đây.
          final h = AccountHealth.of([for (final a in s.vault.accounts) if (!a.hidden) a]), skip = s.vault.ignoredIssues;
          List<Account> open(String kind, List<Account> all) => [for (final a in all) if (!skip.contains('$kind:${a.id}')) a];
          final weak = open('weak', h.weak), none = open('none', h.withoutRecovery), low = open('low', h.lowRecovery), unused = open('unused', h.unused);
          final ignored = [
            for (final (k, all) in [('weak', h.weak), ('none', h.withoutRecovery), ('low', h.lowRecovery), ('unused', h.unused)])
              for (final a in all)
                if (skip.contains('$k:${a.id}')) a,
          ].length;
          final monthAgo = DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
          String names(Iterable<Account> list) => {for (final a in list) a.title}.take(6).join(', ');
          final synced = s.sync.enabled || s.settings.lastExport > monthAgo;
          void go(Widget page) => unawaited(context.push<void>(page));
          String when(int t) => formatTime(context, DateTime.fromMillisecondsSinceEpoch(t));
          final checks = <(bool, IconData, String, String, VoidCallback?)>[
            (s.vault.hasLock, Icons.lock_outline, l.hLock, s.vault.hasLock ? l.hLockOk : l.hLockBad, () => go(const SettingsPage())),
            (
              s.backup.enabled && s.backup.error.value == null && s.settings.lastBackup > monthAgo,
              Icons.save_outlined,
              l.hBackup,
              !s.backup.enabled
                  ? l.hBackupBad
                  : s.backup.error.value != null
                  ? l.backupFailed(describeError(context, s.backup.error.value!))
                  : s.settings.lastBackup > monthAgo
                      ? l.lastBackup(when(s.settings.lastBackup))
                      : l.hBackupOld,
              () => go(const SyncPage())
            ),
            (
              synced,
              Icons.devices_outlined,
              l.hCopy,
              synced ? l.hCopyOk : (s.settings.lastExport > 0 ? l.ctExportOld(when(s.settings.lastExport)) : l.hCopyBad),
              () => go(const ExportPage())
            ),
            if (Platform.isAndroid || isOhos)
              (s.settings.blockScreenshots, Icons.screenshot_outlined, l.hScreen, s.settings.blockScreenshots ? l.on : l.ctTapToTurnOn(l.hScreenBad), () => s.settings.blockScreenshots = true),
            (
              s.settings.clearClipboard > 0,
              Icons.content_paste_off,
              l.clearClipboard,
              s.settings.clearClipboard > 0 ? l.seconds(s.settings.clearClipboard) : l.ctTapToTurnOn(l.ctClipBad),
              () => s.settings.clearClipboard = 30
            ),
            (weak.isEmpty, Icons.key_outlined, l.hWeak, weak.isEmpty ? l.hWeakOk : l.hWeakBad(weak.length, names(weak)), null),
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
              for (final (i, (ok, icon, title, body, fix)) in checks.indexed) ...[
                if (i > 0) const Divider(indent: 56),
                ListTile(
                  leading: Icon(icon),
                  title: Text(title),
                  subtitle: Text(body),
                  trailing: Icon(ok ? Icons.check_circle : Icons.error_outline,
                      color: ok ? context.colors.primary : context.colors.error, semanticLabel: ok ? 'OK' : '!'),
                  onTap: ok ? null : fix,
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
              Section(title: l.ctByAccount, footer: l.ctIgnoreHelp, children: [
                if (weak.isNotEmpty) _Issue(kind: 'weak', icon: Icons.key_outlined, title: l.hWeak, body: l.ctWeakFix, accounts: weak, onOpen: _openSetup),
                if (low.isNotEmpty) _Issue(kind: 'low', icon: Icons.battery_2_bar, title: l.ctLowTitle, body: l.ctLowBody, accounts: low, onOpen: _openRecovery),
                if (none.isEmpty)
                  ListTile(leading: const Icon(Icons.vpn_key_outlined), title: Text(l.hRecovery), subtitle: Text(l.hRecoveryOk))
                else
                  _Issue(kind: 'none', icon: Icons.vpn_key_outlined, title: l.hRecovery, body: l.hRecoveryBad(none.length), accounts: none, onOpen: _openRecovery),
                if (unused.isNotEmpty)
                  _Issue(
                      kind: 'unused',
                      icon: Icons.hourglass_empty,
                      title: l.ctUnusedTitle,
                      body: l.ctUnusedBody,
                      accounts: unused,
                      onOpen: (context, a) => unawaited(showAccountMenu(context, a))),
                if (ignored > 0)
                  ListTile(
                      leading: const Icon(Icons.visibility_off_outlined),
                      title: Text(l.ctIgnored(ignored)),
                      trailing: TextButton(onPressed: () => unawaited(s.vault.restoreIssues()), child: Text(l.ctShowAgain))),
              ]),
          ]);
        },
      ),
    );
  }
}

Future<void> _openRecovery(BuildContext context, Account a) async {
  if (await reauthenticate(context) && context.mounted) await context.push<void>(RecoveryPage(id: a.id));
}

/// Khoá ngắn thì phải bật lại 2FA ở chính dịch vụ. Dịch vụ lạ thì mở bảng thao tác của tài khoản.
void _openSetup(BuildContext context, Account a) {
  final service = Service.ofIssuer(a.issuer);
  service == null ? unawaited(showAccountMenu(context, a)) : unawaited(context.services.device.openUrl(service.setup));
}

/// Một loại vấn đề, mở ra là danh sách tài khoản: chạm để xử lý, hoặc bỏ qua từng mục.
class _Issue extends StatelessWidget {
  const _Issue({required this.kind, required this.icon, required this.title, required this.body, required this.accounts, required this.onOpen});
  final String kind, title, body;
  final IconData icon;
  final List<Account> accounts;
  final void Function(BuildContext, Account) onOpen;

  @override
  Widget build(BuildContext context) => ExpansionTile(
        shape: const Border(),
        leading: Icon(icon),
        title: Text('$title (${accounts.length})'),
        subtitle: Text(body),
        children: [
          for (final a in accounts)
            ListTile(
              leading: ServiceIcon(issuer: a.title, icon: a.icon, size: 34),
              title: Text(a.title.isEmpty ? context.l10n.unnamed : a.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: a.issuer.isEmpty || a.name.isEmpty ? null : Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                  tooltip: context.l10n.ctIgnore,
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => unawaited(context.services.vault.ignoreIssue(kind, a))),
              onTap: () => onOpen(context, a),
            ),
        ],
      );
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
