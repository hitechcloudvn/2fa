import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../data/browser.dart';
import '../platform/bridge.dart';
import '../platform/store.dart';
import 'background_tiles.dart';
import 'common.dart';

/// Trang có tiện ích để tải: tệp nằm cùng các bản cài đặt.
const _extensionUrl = 'https://github.com/hitechcloudvn/2fa/blob/main/docs/TIEN-ICH-TRINH-DUYET.md';

/// Các trình duyệt được lấy mã từ máy này.
class BrowserPage extends StatelessWidget {
  const BrowserPage({super.key});

  Future<void> _connect(BuildContext context) async {
    final s = context.services, l = context.l10n;
    if (!await reauthenticate(context) || !context.mounted) return;
    if (!await s.browser.invite()) {
      if (context.mounted) context.toast(l.browserPortBusy);
      return;
    }
    if (!context.mounted) return s.browser.cancelInvite();
    final name = await showDialog<String>(context: context, builder: (_) => _CodeDialog(s.browser));
    await s.browser.cancelInvite();
    if (name != null && context.mounted) context.toast(l.browserLinked(name));
  }

  Future<void> _openFolder(BuildContext context) async {
    final device = context.services.device;
    final dir = isStore ? await storeExtension(bundledExtension, await device.filesDir()) : bundledExtension;
    await device.openUrl('${dir.uri}');
  }

  Future<void> _remove(BuildContext context, LinkedBrowser b) async {
    final s = context.services, l = context.l10n;
    if (await confirm(context, title: l.browserRemove(b.name), body: l.browserRemoveBody, action: l.remove, danger: true)) {
      await s.browser.removeBrowser(b.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.services, l = context.l10n;
    String time(int t) => formatTime(context, DateTime.fromMillisecondsSinceEpoch(t));
    return Scaffold(
      appBar: AppBar(title: Text(l.browsers)),
      body: ListenableBuilder(
        listenable: Listenable.merge([s.browser, s.settings]),
        builder: (context, _) {
          final browsers = s.browser.browsers, accounts = {for (final a in s.vault.accounts) a.id: a.title};
          final sites = s.browser.sites.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
          return PageBody(
            children: [
              Section(
                footer: l.browsersHelp,
                children: [
                  if (browsers.isEmpty) ListTile(leading: const Icon(Icons.extension_off_outlined), title: Text(l.browserNone)),
                  for (final b in browsers)
                    ListTile(
                      leading: const Icon(Icons.extension_outlined),
                      title: Text(b.name),
                      subtitle: Text(b.lastUsed == 0 ? l.browserAdded(time(b.added)) : l.browserLast(time(b.lastUsed))),
                      trailing: TextButton(onPressed: () => unawaited(_remove(context, b)), child: Text(l.remove)),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          FilledButton.icon(
                            onPressed: () => unawaited(_connect(context)),
                            icon: const Icon(Icons.add_link),
                            label: Text(l.browserLink),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => unawaited(s.device.openUrl(_extensionUrl)),
                            icon: const Icon(Icons.file_download_outlined),
                            label: Text(l.browsersGet),
                          ),
                          if (bundledExtension.existsSync())
                            OutlinedButton.icon(
                              onPressed: () => unawaited(_openFolder(context)),
                              icon: const Icon(Icons.folder_open),
                              label: Text(l.browsersFolder),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Section(
                children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.front_hand_outlined),
                    title: Text(l.browserAsk),
                    subtitle: Text(l.browserAskBody),
                    value: s.settings.browserAsk,
                    onChanged: (x) async {
                      // Tắt là nới lỏng bảo vệ nên phải xác nhận lại.
                      if (x || await reauthenticate(context)) s.settings.browserAsk = x;
                    },
                  ),
                ],
              ),
              // Ứng dụng phải đang chạy thì tiện ích mới lấy được mã.
              if (hasTray) const Section(children: [BackgroundTiles()]),
              if (sites.isNotEmpty)
                Section(
                  title: l.browserSites,
                  children: [
                    for (final e in sites)
                      ListTile(
                        leading: const Icon(Icons.public),
                        title: Text(e.key),
                        subtitle: Text({for (final id in e.value) ?accounts[id]}.join(', ')),
                        trailing: IconButton(
                          tooltip: l.remove,
                          icon: const Icon(Icons.close),
                          onPressed: () => unawaited(s.browser.forgetSite(e.key)),
                        ),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Hiện mã kết nối, tự đóng khi trình duyệt đã nối hoặc mã hết hạn. Trả về tên trình duyệt.
class _CodeDialog extends StatefulWidget {
  const _CodeDialog(this.browser);
  final BrowserService browser;

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  late final _code = widget.browser.pending!;
  late final _before = {for (final b in widget.browser.browsers) b.id};
  late final Timer _tick;
  Duration _left = LinkCode.lifetime;

  @override
  void initState() {
    super.initState();
    _before;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_code.alive) {
        _tick.cancel();
        return Navigator.pop(context);
      }
      setState(() => _left = _code.left);
    });
    widget.browser.addListener(_changed);
  }

  @override
  void dispose() {
    _tick.cancel();
    widget.browser.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final added = widget.browser.browsers.where((b) => !_before.contains(b.id)).firstOrNull;
    if (added == null) return;
    widget.browser.removeListener(_changed);
    _tick.cancel();
    Navigator.pop(context, added.name);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l.browserLink),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 20,
          children: [
            Text(l.browserLinkBody),
            FittedBox(
              child: SelectableText(
                '$_code',
                style: context.texts.headlineSmall?.copyWith(fontWeight: FontWeight.w600, color: context.colors.primary, letterSpacing: 1),
              ),
            ),
            Text(l.expiresIn(formatWait(_left)), style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton.icon(
          onPressed: () => unawaited(copyCode(context.services.settings, '$_code')),
          icon: const Icon(Icons.copy, size: 18),
          label: Text(l.browserCopy),
        ),
      ],
    );
  }
}

/// Hỏi trước khi đưa mã cho trình duyệt. Không ai trả lời thì coi như từ chối, sớm hơn 30 giây là lúc
/// Chrome dừng phần chạy nền của tiện ích.
Future<bool> askToSend(BuildContext context, String browser, Account a, String site) async {
  final l = context.l10n, navigator = Navigator.of(context);
  final route = DialogRoute<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.extension_outlined),
      title: Text(l.browserAskTitle(a.name.isEmpty || a.issuer.isEmpty ? a.title : '${a.issuer} (${a.name})')),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Text(site.isEmpty ? l.browserAskNoSite(browser) : l.browserAskText(browser, site)),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.cancel)),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l.browserSend)),
      ],
    ),
  );
  final timer = Timer(const Duration(seconds: 25), () {
    if (route.isActive) navigator.removeRoute(route);
  });
  try {
    return await navigator.push(route) ?? false;
  } finally {
    timer.cancel();
  }
}
