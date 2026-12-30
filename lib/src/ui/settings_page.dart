import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../platform/bridge.dart';
import 'common.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _canUseDevice = false;
  String _version = '';

  @override
  void initState() {
    super.initState();
    unawaited(context.services.device.canAuthenticate().then((v) {
      if (mounted) setState(() => _canUseDevice = v);
    }));
    if (!isOhos) {
      unawaited(PackageInfo.fromPlatform().then((i) {
        if (mounted) setState(() => _version = '${i.version} (${i.buildNumber})');
      }));
    }
  }

  Future<void> _setPassword() async {
    final v = context.services.vault, l = context.l10n;
    if (!await reauthenticate(context) || !mounted) return;
    final p = await askPassword(context, title: l.appPassword, body: l.appPasswordBody, create: true, minLength: 6);
    if (p == null) return;
    await v.setLock(password: p, deviceAuth: v.deviceAuth);
    if (mounted) context.toast(l.saved);
  }

  Future<void> _removePassword() async {
    final v = context.services.vault, l = context.l10n;
    if (!await reauthenticate(context) || !mounted) return;
    try {
      await v.setLock(password: null, deviceAuth: v.deviceAuth);
      if (mounted) context.toast(l.saved);
    } on Exception {
      if (mounted) context.toast(l.keystoreUnavailable);
    }
  }

  Future<void> _setDevice(bool on) async {
    final v = context.services.vault, l = context.l10n;
    // Bật thì thử luôn, để không tự khoá mình ở ngoài.
    if (!await v.withoutAutoLock(() => v.device.authenticate(l.authReason))) return;
    await v.setLock(password: '', deviceAuth: on);
  }

  /// So đồng hồ máy với giờ máy chủ. Chỉ gọi mạng khi người dùng bấm.
  Future<void> _checkClock() async {
    final s = context.services.settings, l = context.l10n;
    for (final url in ['https://hitechcloud.vn', 'https://www.google.com']) {
      try {
        final sent = DateTime.now();
        final r = await http.head(Uri.parse(url)).timeout(const Duration(seconds: 8));
        final received = DateTime.now();
        final date = r.headers['date'];
        if (date == null) continue;
        // Tiêu đề Date làm tròn xuống giây nên cộng nửa giây.
        final server = HttpDate.parse(date).add(const Duration(milliseconds: 500));
        final middle = sent.add(received.difference(sent) ~/ 2);
        final offset = server.difference(middle).inMilliseconds;
        s.clockOffset = offset.abs() < 2000 ? 0 : offset;
        if (mounted) context.toast(s.clockOffset == 0 ? l.clockOk : l.clockFixed((offset / 1000).round()));
        return;
      } on Exception {
        continue;
      }
    }
    if (mounted) context.toast(l.clockFailed);
  }

  Future<void> _wipe() async {
    final v = context.services.vault, l = context.l10n;
    if (!await reauthenticate(context) || !mounted) return;
    if (!await confirm(context, title: l.wipe, body: l.wipeBody, action: l.wipe, danger: true) || !mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    await v.wipe();
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.services, s = sv.settings, v = sv.vault, l = context.l10n;
    Widget choice<T>(IconData icon, String title, T value, Map<T, String> options, ValueChanged<T> onChanged) => ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(options[value] ?? '$value'),
          onTap: () async {
            final r = await showDialog<(T,)>(
              context: context,
              builder: (c) => SimpleDialog(title: Text(title), children: [
                RadioGroup<T>(
                  groupValue: value,
                  onChanged: (x) => Navigator.pop(c, (x as T,)),
                  child: Column(children: [
                    for (final e in options.entries) RadioListTile<T>(value: e.key, title: Text(e.value)),
                  ]),
                ),
              ]),
            );
            if (r != null) onChanged(r.$1);
          },
        );
    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: ListenableBuilder(
        listenable: Listenable.merge([s, v]),
        builder: (context, _) => PageBody(children: [
          Section(title: l.security, children: [
            ListTile(
              leading: const Icon(Icons.password),
              title: Text(l.appPassword),
              subtitle: Text(v.hasPassword ? l.on : l.off),
              onTap: _setPassword,
              trailing: v.hasPassword ? TextButton(onPressed: _removePassword, child: Text(l.turnOff)) : const Icon(Icons.chevron_right),
            ),
            if (_canUseDevice)
              SwitchListTile(
                  secondary: const Icon(Icons.fingerprint),
                  title: Text(l.deviceUnlock),
                  subtitle: Text(l.deviceUnlockBody),
                  value: v.deviceAuth,
                  onChanged: _setDevice),
            if (v.hasLock)
              choice(Icons.timer_outlined, l.autoLock, s.lockAfter,
                  {0: l.immediately, 10: l.seconds(10), 60: l.minutes(1), 300: l.minutes(5), 600: l.minutes(10)}, (x) => s.lockAfter = x),
            if (Platform.isAndroid || isOhos)
              SwitchListTile(
                  secondary: const Icon(Icons.screenshot_outlined),
                  title: Text(l.blockScreenshots),
                  subtitle: Text(l.blockScreenshotsBody),
                  value: s.blockScreenshots,
                  onChanged: (x) => s.blockScreenshots = x),
            choice(Icons.content_paste_off, l.clearClipboard, s.clearClipboard,
                {0: l.never, 15: l.seconds(15), 30: l.seconds(30), 60: l.minutes(1)}, (x) => s.clearClipboard = x),
          ]),
          Section(title: l.display, children: [
            choice(Icons.palette_outlined, l.theme, s.theme,
                {ThemeMode.system: l.themeSystem, ThemeMode.light: l.themeLight, ThemeMode.dark: l.themeDark}, (x) => s.theme = x),
            choice<String?>(Icons.language, l.language, s.language, {null: l.languageSystem, 'vi': 'Tiếng Việt', 'en': 'English'},
                (x) => s.language = x),
            SwitchListTile(
                secondary: const Icon(Icons.visibility_off_outlined),
                title: Text(l.hideCodes),
                subtitle: Text(l.hideCodesBody),
                value: s.hideCodes,
                onChanged: (x) => s.hideCodes = x),
            SwitchListTile(
                secondary: const Icon(Icons.skip_next_outlined),
                title: Text(l.showNext),
                subtitle: Text(l.showNextBody),
                value: s.showNext,
                onChanged: (x) => s.showNext = x),
          ]),
          Section(title: l.tools, children: [
            ListTile(
                leading: const Icon(Icons.schedule),
                title: Text(l.fixClock),
                subtitle: Text(s.clockOffset == 0 ? l.fixClockBody : l.clockFixed((s.clockOffset / 1000).round())),
                onTap: _checkClock),
            ListTile(
                leading: Icon(Icons.delete_forever_outlined, color: context.colors.error),
                title: Text(l.wipe, style: TextStyle(color: context.colors.error)),
                onTap: _wipe),
          ]),
          Section(title: l.about, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                child: Image.asset('assets/logo.png', height: 44),
              ),
            ),
            ListTile(title: Text(l.version), subtitle: Text(_version)),
            ListTile(
                title: Text(l.website),
                subtitle: const Text('hitechcloud.vn'),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => unawaited(sv.device.openUrl('https://hitechcloud.vn'))),
            ListTile(
                title: Text(l.licenses),
                onTap: () => showLicensePage(context: context, applicationName: 'HiTechCloud 2FA', applicationVersion: _version)),
          ]),
        ]),
      ),
    );
  }
}
