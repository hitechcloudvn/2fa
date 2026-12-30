import 'dart:async';
import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../data/activity.dart';
import '../data/settings.dart';
import '../platform/bridge.dart';
import 'activity_page.dart';
import 'app_icon_tile.dart';
import 'background_tiles.dart';
import 'browser_page.dart';
import 'common.dart';
import 'health_page.dart';
import 'languages.dart';
import 'theme.dart';
import 'update.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _canUseDevice = false;
  String _version = '';
  bool _asking = false;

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
    final p = await askPassword(context, title: l.appPassword, body: l.appPasswordBody, create: true);
    if (p == null) return;
    await v.setLock(password: p, deviceAuth: v.deviceAuth);
    await v.record(Event.lockChanged);
    if (mounted) context.toast(l.saved);
  }

  Future<void> _removePassword() async {
    final v = context.services.vault, l = context.l10n;
    if (!await reauthenticate(context) || !mounted) return;
    try {
      await v.setLock(password: null, deviceAuth: v.deviceAuth);
      await v.record(Event.lockChanged);
      if (mounted) context.toast(l.saved);
    } on Exception {
      if (mounted) context.toast(l.keystoreUnavailable);
    }
  }

  Future<void> _setDevice(bool on) async {
    final v = context.services.vault, l = context.l10n;
    // Mã PIN của máy không được thay cho mật khẩu ứng dụng: phải biết mật khẩu mới mở được lối này.
    if (on && v.hasPassword && (!await reauthenticate(context) || !mounted)) return;
    // Bật thì thử luôn, để không tự khoá mình ở ngoài.
    if (!await v.withoutAutoLock(() => v.device.authenticate(l.authReason))) return;
    try {
      await v.setLock(password: '', deviceAuth: on);
      await v.record(Event.lockChanged);
    } on Exception {
      if (mounted) context.toast(l.keystoreUnavailable);
    }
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

  /// Hỏi GitHub xem đã có bản mới chưa. Chỉ gọi mạng khi người dùng bấm.
  Future<void> _checkUpdate() async {
    final l = context.l10n, client = http.Client();
    setState(() => _asking = true);
    try {
      final (version, page) = await latestRelease(client);
      if (!mounted) return;
      if (!isNewer(version, _version.split(' ').first)) return context.toast(l.updateNone);
      await offerUpdate(context, version, page);
    } on Object {
      if (mounted) context.toast(l.updateFailed);
    } finally {
      client.close();
      if (mounted) setState(() => _asking = false);
    }
  }

  Future<void> _showShortcuts() {
    final l = context.l10n, mod = useMeta ? '⌘' : 'Ctrl+';
    return showDialog<void>(
      context: context,
      builder: (c) => SimpleDialog(title: Text(l.shortcuts), children: [
        for (final (k, text) in [
          ('${mod}F', l.search),
          ('Enter', l.copyFirst),
          ('${mod}1…9', l.copyNth),
          ('${mod}N', l.add),
          ('${mod}L', l.lockNow),
          ('$mod,', l.settings),
          ('Esc', l.clear),
          if (hasGlobalKey && context.services.settings.tray) (Platform.isMacOS ? '⌥⌘2' : 'Ctrl+Shift+F2', l.hotkeyOpen),
        ])
          ListTile(title: Text(text), trailing: Text(k, style: TextStyle(fontWeight: FontWeight.w600, color: c.colors.primary))),
      ]),
    );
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
                  {0: l.immediately, 10: l.seconds(10), 60: l.minutes(1), 300: l.minutes(5), 600: l.minutes(10), if (isDesktop) ...{1800: l.minutes(30), 3600: l.minutes(60)}}, (x) => s.lockAfter = x),
            if (v.hasLock && hasTray)
              SwitchListTile(
                  secondary: const Icon(Icons.bedtime_outlined),
                  title: Text(l.lockWithSystem),
                  subtitle: Text(l.lockWithSystemBody),
                  value: s.lockWithSystem,
                  onChanged: (x) async {
                    // Tắt là nới lỏng bảo vệ nên phải xác nhận lại.
                    if (x || await reauthenticate(context)) s.lockWithSystem = x;
                  }),
            if (v.hasPassword)
              SwitchListTile(
                  secondary: const Icon(Icons.gpp_bad_outlined),
                  title: Text(l.wipeAfter(Settings.wipeLimit)),
                  subtitle: Text(l.wipeAfterBody),
                  value: s.wipeAfterFailures,
                  onChanged: (x) async {
                    if (!await reauthenticate(context) || !context.mounted) return;
                    if (x && !await confirm(context, title: l.wipeAfter(Settings.wipeLimit), body: l.wipeAfterBody, action: l.on, danger: true)) return;
                    s.wipeAfterFailures = x;
                  }),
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
          Section(children: [
            ListTile(
                leading: const Icon(Icons.verified_user_outlined),
                title: Text(l.health),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(const HealthPage())),
            ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text(l.activity),
                subtitle: Text(l.activityBody),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(const ActivityPage())),
          ]),
          Section(title: l.display, children: [
            choice(Icons.brightness_6_outlined, l.theme, s.theme,
                {ThemeMode.system: l.themeSystem, ThemeMode.light: l.themeLight, ThemeMode.dark: l.themeDark}, (x) => s.theme = x),
            _AccentPicker(s),
            if (hasAppIcons) const AppIconTile(),
            SwitchListTile(
                secondary: const Icon(Icons.dark_mode_outlined),
                title: Text(l.pureBlack),
                subtitle: Text(l.pureBlackBody),
                value: s.pureBlack,
                onChanged: (x) => s.pureBlack = x),
            SwitchListTile(
                secondary: const Icon(Icons.density_small),
                title: Text(l.compact),
                subtitle: Text(l.compactBody),
                value: s.compact,
                onChanged: (x) => s.compact = x),
            choice(Icons.format_size, l.codeSize, s.codeSize, {100: l.codeSizeNormal, 125: l.codeSizeLarge, 150: l.codeSizeHuge}, (x) => s.codeSize = x),
            choice(Icons.space_bar, l.grouping, s.grouping, {3: '123 456', 2: '12 34 56', 0: '123456  ${l.groupNone}'}, (x) => s.grouping = x),
            choice<String?>(Icons.language, l.language, s.language, {null: l.languageSystem, ...languageNames},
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
            if (Platform.isAndroid || (hasTray && s.tray))
              SwitchListTile(
                  secondary: const Icon(Icons.close_fullscreen),
                  title: Text(l.minimizeOnCopy),
                  subtitle: Text(l.minimizeOnCopyBody),
                  value: s.minimizeOnCopy,
                  onChanged: (x) => s.minimizeOnCopy = x),
          ]),
          if (hasHomeShortcuts)
            Section(children: [
              SwitchListTile(
                  secondary: const Icon(Icons.widgets_outlined),
                  title: Text(l.quickNames),
                  subtitle: Text(Platform.isIOS ? l.quickNamesBodyIos : l.quickNamesBody),
                  value: s.quickNames,
                  onChanged: (x) => s.quickNames = x),
            ]),
          if (hasTray) const Section(children: [BackgroundTiles()]),
          Section(title: l.tools, children: [
            if (isDesktop)
              ListTile(
                  leading: const Icon(Icons.extension_outlined),
                  title: Text(l.browsers),
                  subtitle: Text(l.browsersBody),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(const BrowserPage())),
            ListTile(
                leading: const Icon(Icons.schedule),
                title: Text(l.fixClock),
                subtitle: Text(s.clockOffset == 0 ? l.fixClockBody : l.clockFixed((s.clockOffset / 1000).round())),
                onTap: _checkClock),
            if (isDesktop) ListTile(leading: const Icon(Icons.keyboard_outlined), title: Text(l.shortcuts), onTap: _showShortcuts),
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
            if (_version.isNotEmpty)
              ListTile(
                  title: Text(l.update),
                  subtitle: Text(l.updateBody),
                  trailing: _asking ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null,
                  onTap: _asking ? null : _checkUpdate),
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

class _AccentPicker extends StatelessWidget {
  const _AccentPicker(this.settings);
  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, dark = Theme.of(context).brightness == Brightness.dark;
    return ListTile(
      leading: const Icon(Icons.palette_outlined),
      title: Text(l.accent),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final a in Accent.values)
            if (dark ? accentColors[a]!.$2 : accentColors[a]!.$1 case final color)
              Semantics(
                selected: settings.accent == a,
                button: true,
                child: Tooltip(
                  message: switch (a) {
                    Accent.ocean => l.accentOcean,
                    Accent.jade => l.accentJade,
                    Accent.violet => l.accentViolet,
                    Accent.rose => l.accentRose,
                    Accent.graphite => l.accentGraphite,
                  },
                  child: InkResponse(
                    radius: 24,
                    onTap: () => settings.accent = a,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 40,
                      height: 40,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(width: 2, color: settings.accent == a ? color : Colors.transparent)),
                      child: DecoratedBox(
                          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                          child: settings.accent == a
                              ? Icon(Icons.check, size: 18, color: dark ? Colors.black : Colors.white)
                              : null),
                    ),
                  ),
                ),
              ),
        ]),
      ),
    );
  }
}
