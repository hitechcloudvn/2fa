import 'dart:async';
import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../data/activity.dart';
import '../data/settings.dart';
import '../platform/bridge.dart';
import '../platform/store.dart';
import 'account_card.dart';
import 'activity_page.dart';
import 'app_icon_tile.dart';
import 'background_tiles.dart';
import 'browser_page.dart';
import 'common.dart';
import 'devices_page.dart';
import 'health_page.dart';
import 'home_page.dart' show layoutChoices;
import 'languages.dart';
import 'theme.dart';
import 'update.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.find = ''});

  /// Chữ tìm sẵn khi mở trang.
  final String find;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _canUseDevice = false;
  String _version = '';
  bool _asking = false;
  late final _query = TextEditingController(text: widget.find)..addListener(() => setState(() {}));

  /// Nhóm đang xem riêng. Null là xem hết.
  String? _group;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// Chữ của một dòng cài đặt, để tìm. Dòng nào không phải [ListTile] thì bọc trong [_Words].
  static String _text(Widget? w) => switch (w) {
        final Text t => t.data ?? '',
        final ListTile t => '${_text(t.title)} ${_text(t.subtitle)}',
        final SwitchListTile t => '${_text(t.title)} ${_text(t.subtitle)}',
        final _Words t => t.words.join(' '),
        _ => '',
      };

  /// Lọc theo nhóm và theo chữ đang tìm. Nhóm không tên đi theo nhóm có tên đứng ngay trước.
  List<Widget> _filter(List<Section> all) {
    final words = foldText(_query.text).split(' ').where((w) => w.isNotEmpty);
    bool fits(String t) => words.every(foldText(t).contains);
    String? group;
    return [
      for (final x in all)
        if ((group = x.title ?? group) == _group || _group == null || words.isNotEmpty)
          if (words.isEmpty || fits(x.title ?? ''))
            x
          else if ([for (final w in x.children) if (fits(_text(w))) w] case final found when found.isNotEmpty)
            Section(title: x.title, children: found),
    ];
  }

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
          ('↑ ↓ ← →', l.uiKeyMove),
          ('Enter', l.uiKeyCopy),
          ('${mod}K', l.uiPalette),
          (useMeta ? '⇧⌘H' : 'Ctrl+Shift+H', l.uiPrivacyOn),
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
    final swipes = {
      SwipeAction.none: l.uiNothing,
      SwipeAction.copyNext: l.uiCopyNext,
      SwipeAction.pin: l.pin,
      SwipeAction.edit: l.edit,
      SwipeAction.trash: l.moveToTrash,
    };
    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: ListenableBuilder(
        listenable: Listenable.merge([s, v]),
        builder: (context, _) {
          final all = <Section>[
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
            _Words([l.accent, l.uiAccentCustom], child: _AccentPicker(s)),
            SwitchListTile(
                secondary: const Icon(Icons.contrast),
                title: Text(l.uiContrast),
                subtitle: Text(l.uiContrastBody),
                value: s.highContrast,
                onChanged: (x) => s.highContrast = x),
            if (hasAppIcons) const AppIconTile(),
            SwitchListTile(
                secondary: const Icon(Icons.dark_mode_outlined),
                title: Text(l.pureBlack),
                subtitle: Text(l.pureBlackBody),
                value: s.pureBlack,
                onChanged: (x) => s.pureBlack = x),
            choice<String?>(Icons.language, l.language, s.language, {null: l.languageSystem, ...languageNames},
                (x) => s.language = x),
          ]),
          Section(title: l.uiGroupList, children: [
            _Words([l.uiPreview], child: _Preview(s)),
            choice(Icons.view_agenda_outlined, l.uiLayout, s.layout, {for (final (_, x, title) in layoutChoices(l)) x: title}, (x) => s.layout = x),
            choice(Icons.format_size, l.codeSize, s.codeSize, {100: l.codeSizeNormal, 125: l.codeSizeLarge, 150: l.codeSizeHuge}, (x) => s.codeSize = x),
            choice(Icons.space_bar, l.grouping, s.grouping, {3: '123 456', 2: '12 34 56', 0: '123456  ${l.groupNone}'}, (x) => s.grouping = x),
            choice(Icons.timelapse, l.uiTimer, s.timerStyle,
                {TimerStyle.ring: l.uiTimerRing, TimerStyle.bar: l.uiTimerBar, TimerStyle.number: l.uiTimerNumber}, (x) => s.timerStyle = x),
            SwitchListTile(
                secondary: const Icon(Icons.format_color_fill),
                title: Text(l.uiBrand),
                subtitle: Text(l.uiBrandBody),
                value: s.brandColor,
                onChanged: (x) => s.brandColor = x),
            SwitchListTile(
                secondary: const Icon(Icons.skip_next_outlined),
                title: Text(l.showNext),
                subtitle: Text(l.showNextBody),
                value: s.showNext,
                onChanged: (x) => s.showNext = x),
            SwitchListTile(
                secondary: const Icon(Icons.visibility_off_outlined),
                title: Text(l.hideCodes),
                subtitle: Text(l.hideCodesBody),
                value: s.hideCodes,
                onChanged: (x) => s.hideCodes = x),
            SwitchListTile(
                secondary: const Icon(Icons.shield_outlined), title: Text(l.uiPrivacyOn), value: s.privacy, onChanged: (x) => s.privacy = x),
            if (isDesktop || MediaQuery.sizeOf(context).longestSide >= 1100)
              SwitchListTile(
                  secondary: const Icon(Icons.vertical_split_outlined),
                  title: Text(l.uiPane),
                  subtitle: Text(l.uiPaneBody),
                  value: s.detailPane,
                  onChanged: (x) => s.detailPane = x),
          ]),
          Section(title: l.uiGroupActions, children: [
            choice(Icons.touch_app_outlined, l.uiTap, s.tap,
                {TapAction.copy: l.browserCopy, TapAction.doubleTap: l.uiTapDouble, TapAction.view: l.uiTapView}, (x) => s.tap = x),
            // Chỉ vuốt được bằng ngón tay hoặc bút.
            if (!Platform.isMacOS) ...[
              choice(Icons.swipe_right_outlined, l.uiSwipeRight, s.swipeRight, swipes, (x) => s.swipeRight = x),
              choice(Icons.swipe_left_outlined, l.uiSwipeLeft, s.swipeLeft, swipes, (x) => s.swipeLeft = x),
            ],
            choice(Icons.update, l.uiNextEarly, s.nextEarly, {0: l.never, for (final n in const [2, 3, 5, 8, 10]) n: l.uiNextEarlyAt(n)}, (x) => s.nextEarly = x),
            if (isMobile)
              SwitchListTile(
                  secondary: const Icon(Icons.vibration),
                  title: Text(l.uiHaptic),
                  subtitle: Text(l.uiHapticBody),
                  value: s.haptic,
                  onChanged: (x) => s.haptic = x),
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
          if (hasTray) Section(children: [_Words([l.tray, l.trayBody, l.autostart], child: const BackgroundTiles())]),
          Section(title: l.tools, children: [
            DeviceNameTile(settings: s),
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
            _Words(const ['HiTechCloud'],
              child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                child: Image.asset('assets/logo.png', height: 44),
              ),
            )),
            ListTile(title: Text(l.version), subtitle: Text(_version)),
            if (_version.isNotEmpty)
              ListTile(
                  title: Text(l.update),
                  subtitle: Text(isStore ? l.updateStoreBody : l.updateBody),
                  trailing: _asking ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null,
                  onTap: _asking
                      ? null
                      : isStore
                          ? () => unawaited(sv.device.openUrl(storeUpdates))
                          : _checkUpdate),
            ListTile(
                title: Text(l.website),
                subtitle: const Text('hitechcloud.vn'),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => unawaited(sv.device.openUrl('https://hitechcloud.vn'))),
            ListTile(
                title: Text(l.licenses),
                onTap: () => showLicensePage(context: context, applicationName: 'HiTechCloud 2FA', applicationVersion: _version)),
          ]),
          ];
          final shown = _filter(all);
          return PageBody(children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: _query,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                    hintText: l.uiFind,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.text.isEmpty ? null : IconButton(tooltip: l.clear, icon: const Icon(Icons.close), onPressed: _query.clear)),
              ),
            ),
            if (_query.text.isEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(spacing: 8, children: [
                  for (final t in [null, for (final x in all) ?x.title])
                    ChoiceChip(label: Text(t ?? l.all), selected: _group == t, showCheckmark: false, onSelected: (_) => setState(() => _group = t)),
                ]),
              )
            else
              const SizedBox(height: 8),
            ...shown,
            if (shown.isEmpty)
              Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(l.uiFindNone, textAlign: TextAlign.center, style: TextStyle(color: context.colors.onSurfaceVariant))),
          ]);
        },
      ),
    );
  }
}

/// Cho biết chữ của một dòng không phải [ListTile], để ô tìm thấy được nó.
class _Words extends StatelessWidget {
  const _Words(this.words, {required this.child});
  final List<String> words;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Một thẻ mẫu đổi theo các tuỳ chọn hiển thị ngay khi chọn.
class _Preview extends StatefulWidget {
  const _Preview(this.settings);
  final Settings settings;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  final _tick = ValueNotifier(0);
  late final Timer _timer;
  // Khoá mẫu của mọi tài liệu về TOTP, không thuộc về ai.
  static final _sample = Account(id: 'mau', issuer: 'HiTechCloud', name: 'an@hitechcloud.vn', secret: base32Decode('JBSWY3DPEHPK3PXP'));

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick.value++);
  }

  @override
  void dispose() {
    _timer.cancel();
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        color: context.colors.surfaceContainer,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.l10n.uiPreview, style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
          const SizedBox(height: 8),
          // Chỉ để nhìn: bấm vào không chép mã của tài khoản không có thật.
          ExcludeSemantics(
            child: ExcludeFocus(
              child: IgnorePointer(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: widget.settings.layout == CardLayout.grid ? 200 : 480),
                    child: AccountCard(account: _sample, tick: _tick, now: clockOf(widget.settings), onMenu: () {}, onPick: () {}),
                  ),
                ),
              ),
            ),
          ),
        ]),
      );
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
            if (accentColors[a] ?? accentPair(Color(settings.customAccent)) case (final light, final deep))
              if (dark ? deep : light case final color)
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
                      Accent.indigo => l.uiAccentIndigo,
                      Accent.lagoon => l.uiAccentLagoon,
                      Accent.forest => l.uiAccentForest,
                      Accent.amber => l.uiAccentAmber,
                      Accent.brick => l.uiAccentBrick,
                      Accent.plum => l.uiAccentPlum,
                      Accent.custom => l.uiAccentCustom,
                    },
                    child: InkResponse(
                      radius: 24,
                      onTap: () {
                        settings.accent = a;
                        if (a == Accent.custom) unawaited(showDialog<void>(context: context, builder: (_) => _HueDialog(settings)));
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 40,
                        height: 40,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                            shape: BoxShape.circle, border: Border.all(width: 2, color: settings.accent == a ? color : Colors.transparent)),
                        child: DecoratedBox(
                            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                            child: a == Accent.custom || settings.accent == a
                                ? Icon(a == Accent.custom ? Icons.colorize : Icons.check, size: 18, color: dark ? Colors.black : Colors.white)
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

/// Tự chọn màu nhấn bằng sắc màu và độ tươi. Không cho chỉnh độ sáng, vì đó là phần quyết định chữ có đọc được hay không.
class _HueDialog extends StatefulWidget {
  const _HueDialog(this.settings);
  final Settings settings;

  @override
  State<_HueDialog> createState() => _HueDialogState();
}

class _HueDialogState extends State<_HueDialog> {
  late var _color = HSLColor.fromColor(Color(widget.settings.customAccent)).withLightness(.5);

  void _apply([double? _]) => widget.settings.customAccent = _color.toColor().toARGB32();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final (light, dark) = accentPair(_color.toColor());
    Widget sample(Color color, Color back) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.colors.outlineVariant)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('123 456', style: TextStyle(color: color, fontSize: 24, fontWeight: FontWeight.w600)),
            ),
          ),
        );
    Widget slider(String name, double value, double max, HSLColor Function(double) next, List<Color> track) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name),
          const SizedBox(height: 8),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
                activeTrackColor: Colors.transparent, inactiveTrackColor: Colors.transparent, thumbColor: light, overlayShape: SliderComponentShape.noOverlay),
            child: Stack(alignment: Alignment.center, children: [
              Positioned.fill(
                  child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: LinearGradient(colors: track)))),
              Slider(
                  value: value,
                  max: max,
                  semanticFormatterCallback: (v) => '$name ${(v / max * 100).round()}%',
                  onChanged: (v) => setState(() => _color = next(v)),
                  onChangeEnd: _apply),
            ]),
          ),
        ]);
    return AlertDialog(
      title: Text(l.uiAccentCustom),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            ExcludeSemantics(
              child: Row(spacing: 10, children: [
                sample(light, Colors.white),
                sample(dark, const Color(0xFF151C29)),
              ]),
            ),
            const SizedBox(height: 20),
            slider(l.uiAccentHue, _color.hue, 360, (v) => _color.withHue(v),
                [for (var h = 0; h <= 360; h += 60) HSLColor.fromAHSL(1, h.toDouble(), _color.saturation, .5).toColor()]),
            const SizedBox(height: 16),
            slider(l.uiAccentVivid, _color.saturation, 1, (v) => _color.withSaturation(v),
                [for (final x in const [0.0, 1.0]) HSLColor.fromAHSL(1, _color.hue, x, .5).toColor()]),
            const SizedBox(height: 14),
            Text(l.uiAccentFixed, style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
          ]),
        ),
      ),
      actions: [
        FilledButton(
            onPressed: () {
              _apply();
              Navigator.pop(context);
            },
            child: Text(l.done)),
      ],
    );
  }
}
