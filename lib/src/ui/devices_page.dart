import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../data/activity.dart';
import '../data/paired.dart';
import '../data/pairing.dart';
import '../data/settings.dart';
import '../data/vault.dart';
import '../platform/bluetooth.dart';
import '../platform/bridge.dart';
import '../platform/nfc.dart';
import 'account_menu.dart';
import 'add_flow.dart';
import 'common.dart';
import 'nfc_sheet.dart';
import 'sync_page.dart';

String relayOf(Settings s) => s.relayUrl ?? defaultRelay;

/// Mở lời mời ở máy này. Có [only] thì chỉ gửi các tài khoản đó sang. Trả về true nếu đã xong.
Future<bool> inviteDevice(BuildContext context, {List<Account>? only}) async =>
    await reauthenticate(context) && context.mounted && (await context.push<bool>(_InvitePage(only: only)) ?? false);

/// Vào máy kia bằng nội dung mã QR hoặc mã gõ tay. Không có [code] thì hỏi người dùng. [nfc] là mã lấy bằng cách chạm.
Future<void> joinDevice(BuildContext context, {String? code, bool nfc = false}) async {
  // Ghép máy là trao mọi khoá cho máy kia, nên phải chắc là chính chủ.
  if (!await reauthenticate(context) || !context.mounted) return;
  final got = code != null ? (code, nfc) : await showDialog<(String, bool)>(context: context, builder: (_) => const _CodeDialog());
  if (got != null && context.mounted) await context.push<void>(_JoinPage(got.$1, nfc: got.$2));
}

/// Đổi tên máy này. Để trống thì về lại tên kiểu máy.
class DeviceNameTile extends StatelessWidget {
  const DeviceNameTile({super.key, required this.settings});
  final Settings settings;

  Future<void> _edit(BuildContext context, String now) async {
    final l = context.l10n;
    final name = await askText(context, title: l.myDeviceName, label: l.myDeviceName, body: l.myDeviceNameBody, initial: now);
    if (name != null) settings.deviceName = name.length > 40 ? name.substring(0, 40) : name;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: settings,
        builder: (context, _) => FutureBuilder(
          future: deviceNameOf(settings),
          initialData: settings.deviceName ?? deviceName(),
          builder: (context, name) => ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: Text(context.l10n.myDeviceName),
              subtitle: Text(name.data!),
              trailing: settings.deviceName == null
                  ? const Icon(Icons.edit_outlined, size: 20)
                  : IconButton(tooltip: context.l10n.myDeviceNameReset, icon: const Icon(Icons.undo, size: 20), onPressed: () => settings.deviceName = null),
              onTap: () => unawaited(_edit(context, name.data!))),
        ),
      );
}

(IconData, String) _routeLabel(BuildContext context, PairingRoute r) => switch (r) {
      PairingRoute.wifi => (Icons.wifi, context.l10n.viaWifi),
      PairingRoute.internet => (Icons.public, context.l10n.viaInternet),
      PairingRoute.bluetooth => (Icons.bluetooth, context.l10n.viaBluetooth),
    };

/// Kết nối các máy của người dùng với nhau.
class DevicesPage extends StatelessWidget {
  const DevicesPage({super.key});

  Future<void> _forget(BuildContext context, PairedDevice d) async {
    final l = context.l10n, v = context.services.vault;
    if (await confirm(context, title: l.pairedForget(d.name), body: l.pairedForgetBody, action: l.pairedForgetAction)) await v.forgetPaired(d);
  }

  Widget _paired(BuildContext context, PairedDevice d) {
    final l = context.l10n;
    final (icon, route) = _routeLabel(context, d.route);
    return ListTile(
        leading: Icon(icon),
        title: Text(d.name.isEmpty ? l.devices : d.name),
        subtitle: Text([
          [formatTime(context, d.time), route, if (d.nfc) 'NFC'].join('  ·  '),
          if (d.sentOnly) l.pairedPartial,
          d.quantumSafe ? l.quantumSafeShort : l.quantumOldShort,
        ].join('\n')),
        isThreeLine: true,
        trailing: IconButton(tooltip: l.pairedForgetAction, icon: const Icon(Icons.close, size: 20), onPressed: () => unawaited(_forget(context, d))));
  }

  Future<void> _editRelay(BuildContext context) async {
    final s = context.services.settings, l = context.l10n;
    final text = await askText(context, title: l.relayServer, label: l.address, body: l.relayHelp, initial: relayOf(s).isEmpty ? 'https://' : relayOf(s));
    if (text == null || !context.mounted) return;
    final url = text.replaceFirst(RegExp(r'/+$'), ''), u = Uri.tryParse(url);
    if (url == 'https:') return s.relayUrl = null;
    if (u == null || u.host.isEmpty || (u.scheme != 'https' && !(u.scheme == 'http' && isPrivateHost(u.host)))) {
      return context.toast(u == null || u.host.isEmpty ? l.urlInvalid : l.httpsRequired);
    }
    try {
      final r = await http.get(Uri.parse('$url/v1/health')).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200 || r.body != 'ok') throw const FormatException();
    } on Exception {
      if (context.mounted) context.toast(l.relayBad);
      return;
    }
    s.relayUrl = url;
    if (context.mounted) context.toast(l.saved);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.services, l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.devices)),
      body: ListenableBuilder(
        listenable: Listenable.merge([s.vault, s.sync, s.settings]),
        builder: (context, _) {
          final relay = relayOf(s.settings), provider = s.sync.provider, paired = s.vault.status == VaultStatus.unlocked ? s.vault.paired : const <PairedDevice>[];
          return PageBody(children: [
            Section(title: l.pairTitle, footer: l.pairFooter, children: [
              ListTile(
                  leading: Icon(Icons.qr_code_2, color: context.colors.primary),
                  title: Text(l.inviteTitle),
                  subtitle: Text(l.inviteBody),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => unawaited(inviteDevice(context))),
              ListTile(
                  leading: Icon(Icons.login, color: context.colors.primary),
                  title: Text(l.joinTitle),
                  subtitle: Text(l.joinBody),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => unawaited(joinDevice(context))),
              DeviceNameTile(settings: s.settings),
            ]),
            if (paired.isNotEmpty)
              Section(title: l.pairedTitle, footer: l.pairedFooter, children: [
                for (final (i, d) in paired.indexed) ...[if (i > 0) const Divider(indent: 56), _paired(context, d)],
              ]),
            Section(title: l.keepInSync, footer: l.keepInSyncFooter, children: [
              if (provider == null)
                ListTile(leading: const Icon(Icons.cloud_off_outlined), title: Text(l.syncOff), subtitle: Text(l.syncOffBody))
              else
                ListTile(
                    leading: Icon(syncProvider(context, provider).$1, color: context.colors.primary),
                    title: Text(syncProvider(context, provider).$2),
                    subtitle: Text(s.sync.lastSync == null ? l.waiting : l.lastSync(formatTime(context, s.sync.lastSync!))),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(const SyncPage())),
              ListTile(
                  leading: const Icon(Icons.dns_outlined),
                  title: Text(l.relayServer),
                  subtitle: Text(relay.isEmpty ? l.relayNone : relay),
                  trailing: const Icon(Icons.edit_outlined, size: 20),
                  onTap: () => unawaited(_editRelay(context))),
            ]),
          ]);
        },
      ),
    );
  }
}

/// Quét hoặc gõ mã của máy kia.
class _CodeDialog extends StatefulWidget {
  const _CodeDialog();

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _field = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final text = await scanText(context, PairingOffer.looksLike);
    if (text != null && mounted) Navigator.pop(context, (text, false));
  }

  Future<void> _tap() async {
    final text = await readTag(context, accept: PairingOffer.looksLike);
    if (text != null && mounted) Navigator.pop(context, (text, true));
  }

  void _submit() {
    final text = _field.text.trim();
    try {
      if (!PairingOffer.looksLike(text)) PairingCode.parse(text);
      Navigator.pop(context, (text, false));
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.joinTitle),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
            Text(l.joinHelp),
            if (canScanCamera) FilledButton.icon(onPressed: _scan, icon: const Icon(Icons.qr_code_scanner), label: Text(l.scanQr)),
            IfNfc(child: OutlinedButton.icon(onPressed: _tap, icon: const Icon(Icons.nfc), label: Text(l.tapOther))),
            TextField(
                controller: _field,
                autofocus: !canScanCamera,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(labelText: l.enterCode, hintText: 'ABCDE-FGHJK-MNPQ', errorText: _error, errorMaxLines: 3)),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(onPressed: _submit, child: Text(l.connect)),
      ],
    );
  }
}

/// Khung chung của hai trang ghép nối: một biểu tượng, một câu, phần giữa, rồi các nút.
class _Step extends StatelessWidget {
  const _Step({required this.icon, required this.title, this.body, this.children = const [], this.busy = false, this.color});
  final IconData icon;
  final String title;
  final String? body;
  final bool busy;
  final Color? color;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.colors.primary;
    return PageBody(padding: const EdgeInsets.fromLTRB(24, 20, 24, 32), children: [
      Center(
        child: SizedBox.square(
          dimension: 76,
          child: Stack(alignment: Alignment.center, children: [
            Container(decoration: BoxDecoration(shape: BoxShape.circle, color: c.withValues(alpha: .12))),
            if (busy) const SizedBox.square(dimension: 76, child: CircularProgressIndicator(strokeWidth: 3)),
            Icon(icon, size: 34, color: c),
          ]),
        ),
      ),
      const SizedBox(height: 18),
      Text(title, textAlign: TextAlign.center, style: context.texts.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
      if (body != null) ...[
        const SizedBox(height: 8),
        Text(body!, textAlign: TextAlign.center, style: TextStyle(color: context.colors.onSurfaceVariant, height: 1.5)),
      ],
      const SizedBox(height: 22),
      ...children,
    ]);
  }
}

/// Sáu số để so hai màn hình.
class _Match extends StatelessWidget {
  const _Match(this.code);
  final String code;

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          margin: const EdgeInsets.only(bottom: 24),
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
          decoration: BoxDecoration(
              color: context.colors.primary.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: context.colors.primary.withValues(alpha: .3))),
          child: Text('${code.substring(0, 3)} ${code.substring(3)}',
              style: context.texts.displaySmall?.copyWith(
                  color: context.colors.primary, fontWeight: FontWeight.w700, letterSpacing: 3, fontFeatures: const [FontFeature.tabularFigures()])),
        ),
      );
}

/// Nói rõ phiên này có chịu được máy tính lượng tử hay không, lấy từ cách hai máy thật sự đã thoả thuận khoá.
class _Protection extends StatelessWidget {
  const _Protection(this.safe, this.route);
  final bool safe;
  final PairingRoute route;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, soft = context.colors.onSurfaceVariant;
    final (icon, via) = _routeLabel(context, route);
    Widget line(IconData icon, Color color, String text) => Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
          Icon(icon, size: 20, color: color),
          Expanded(child: Text(text, style: context.texts.bodyMedium?.copyWith(color: soft, height: 1.4))),
        ]);
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(spacing: 8, children: [
        line(safe ? Icons.verified_user_outlined : Icons.shield_outlined, safe ? context.colors.primary : context.colors.error, safe ? l.quantumSafe : l.quantumOld),
        line(icon, soft, via),
      ]),
    );
  }
}

/// Tiến độ khi chuyển qua Bluetooth. Đường mạng thì xong ngay nên không hiện.
class _TransferBar extends StatelessWidget {
  const _TransferBar(this.progress);
  final ValueListenable<Transfer?> progress;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: progress,
        builder: (context, t, _) => t == null
            ? const SizedBox.shrink()
            : Column(spacing: 10, children: [
                LinearProgressIndicator(value: t.ratio, borderRadius: BorderRadius.circular(8), minHeight: 8),
                Text(['${(t.ratio * 100).floor()}%', if (t.speed > 0) '${(t.speed / 1024).toStringAsFixed(1)} KB/s'].join('  ·  '),
                    style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
              ]),
      );
}

/// Vì sao chưa có đường Bluetooth và cách bật. Máy không có Bluetooth thì không nói gì.
class _BluetoothHint extends StatelessWidget {
  const _BluetoothHint(this.status, {required this.onRetry});
  final BluetoothStatus? status;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    if (status != BluetoothStatus.off && status != BluetoothStatus.denied) return const SizedBox.shrink();
    final denied = status == BluetoothStatus.denied;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 8, children: [
          Icon(Icons.bluetooth_disabled, size: 20, color: context.colors.onSurfaceVariant),
          Flexible(child: Text(denied ? l.bluetoothDenied : l.bluetoothOff, style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant))),
        ]),
        Wrap(alignment: WrapAlignment.center, children: [
          if (denied && isMobile) TextButton(onPressed: () => unawaited(Bluetooth.shared.openSettings()), child: Text(l.nearOpenSettings)),
          TextButton(onPressed: onRetry, child: Text(l.retry)),
        ]),
      ]),
    );
  }
}

enum _Phase { opening, waiting, confirm, busy, done, failed }

class _InvitePage extends StatefulWidget {
  const _InvitePage({this.only});
  final List<Account>? only;

  @override
  State<_InvitePage> createState() => _InvitePageState();
}

class _InvitePageState extends State<_InvitePage> {
  _Phase _phase = _Phase.opening;
  Invitation? _invitation;
  PairingGuest? _guest;
  String _message = '';
  bool _keep = false;

  /// Đang cho chạm NFC. Đã có máy chạm vào.
  bool _nfc = false, _tapped = false;
  Timer? _clock;
  DateTime _until = DateTime.now();

  @override
  void initState() {
    super.initState();
    // Khoá ứng dụng giữa chừng thì trang này đóng, nên nới thời gian tự khoá tới khi lời mời hết hạn.
    unawaited(context.services.vault.withoutAutoLock(_open, limit: Invitation.lifetime));
  }

  @override
  void dispose() {
    _clock?.cancel();
    unawaited(Nfc.stopSharing());
    unawaited(_invitation?.close());
    super.dispose();
  }

  void _show(_Phase p, [String message = '']) {
    if (mounted) {
      setState(() {
        _phase = p;
        _message = message;
      });
    }
  }

  Future<void> _open() async {
    final s = context.services;
    await _invitation?.close();
    _invitation = null;
    _nfc = _tapped = false;
    try {
      final i = await Invitation.open(relayOf(s.settings), name: await deviceNameOf(s.settings));
      if (!mounted) return await i.close();
      _invitation = i;
      _keep = widget.only == null && _mode == KeepInSync.existing;
      _until = DateTime.now().add(Invitation.lifetime);
      _clock?.cancel();
      _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
      _show(_Phase.waiting);
      unawaited(_shareByNfc(i));
      final guest = await i.host.waitForGuest(Invitation.lifetime);
      if (!mounted || _invitation != i) return;
      _clock?.cancel();
      unawaited(Nfc.stopSharing());
      _guest = guest;
      // Không ai tới, hoặc khách đi đường khác, thì tắt sóng ngay.
      if (guest == null) unawaited(i.close());
      if (guest != null && guest.route != PairingRoute.bluetooth) i.bluetooth.close();
      guest == null ? _show(_Phase.failed, context.l10n.inviteExpired) : _show(_Phase.confirm);
    } on Object catch (e) {
      if (mounted) _show(_Phase.failed, describeError(context, e));
    }
  }

  Future<void> _shareByNfc(Invitation i) async {
    final on = await Nfc.share('${i.host.offer}', onTapped: () => _tapped = true);
    if (!mounted || _invitation != i || _phase != _Phase.waiting) return on ? Nfc.stopSharing() : null;
    setState(() => _nfc = on);
  }

  KeepInSync get _mode {
    final s = context.services;
    return keepInSyncMode(s.sync, relayOf(s.settings), lan: _invitation?.nearby ?? true);
  }

  void _again() {
    _show(_Phase.opening);
    unawaited(context.services.vault.withoutAutoLock(_open, limit: Invitation.lifetime));
  }

  Future<void> _remember(PairingGuest guest) => context.services.vault.rememberPaired(PairedDevice(guest.name,
      device: guest.device, route: guest.route, quantumSafe: guest.quantumSafe, nfc: _tapped, sentOnly: widget.only != null));

  Future<void> _setKeep(bool on) async {
    final s = context.services, l = context.l10n;
    if (on && s.backup.password == null) {
      final p = await askPassword(context, title: l.createBackupPassword, body: l.backupPasswordBody, create: true);
      if (p == null) return;
      await s.sync.changePassword(p);
    }
    if (mounted) setState(() => _keep = on);
  }

  Future<void> _accept() async {
    final s = context.services, l = context.l10n, guest = _guest!, only = widget.only, relay = relayOf(s.settings);
    var sent = false;
    _show(_Phase.busy);
    try {
      if (only != null) {
        sent = true;
        await guest.exchange(PairingPayload([for (final a in only) a.copyWith(hidden: false)], oneWay: true));
        await s.vault.record(Event.paired, guest.name);
        await _remember(guest);
        await _invitation!.delivered(guest);
        return _show(_Phase.done, l.sentCount(only.length));
      }
      Map<String, Object?>? config;
      if (_keep) {
        final password = s.backup.password!;
        if (!s.sync.enabled) {
          final group = RelayStore.newGroup(relay);
          await s.sync.connect(relay.isEmpty ? {...group, 'provider': 'hub'} : group, password);
          await s.vault.record(Event.syncOn, relay.isEmpty ? l.syncHub : l.syncRelay);
        }
        config = await shareableConfig(s.sync);
      }
      sent = true;
      final theirs = await guest.exchange(PairingPayload(s.vault.everything, sync: config, password: config == null ? null : s.backup.password, device: await s.vault.ownDeviceId()));
      final added = await receiveAccounts(s.vault, theirs, guest.name, host: true);
      if (mounted) await _remember(guest);
      _show(_Phase.done, [l.receivedCount(added), if (config != null) l.nowInSync].join('\n'));
    } on Object catch (e) {
      // Báo cho máy kia biết để khỏi chờ.
      if (!sent) unawaited(guest.refuse().catchError((Object _) {}));
      if (mounted) _show(_Phase.failed, describeError(context, e));
    }
  }

  Future<void> _refuse() async {
    unawaited(_guest!.refuse().catchError((Object _) {}));
    await context.services.vault.withoutAutoLock(_open, limit: Invitation.lifetime);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.services, l = context.l10n, i = _invitation, mode = _mode;
    return Scaffold(
      appBar: AppBar(title: Text(widget.only == null ? l.inviteTitle : l.sendToDevice)),
      body: switch (_phase) {
        _Phase.opening => _Step(icon: Icons.wifi_tethering, title: l.preparing, busy: true),
        _Phase.waiting => PageBody(padding: const EdgeInsets.fromLTRB(24, 12, 24, 32), children: [
            Text(widget.only == null ? l.inviteHelp : l.sendHelp(widget.only!.length), textAlign: TextAlign.center, style: const TextStyle(height: 1.5)),
            const SizedBox(height: 16),
            Center(child: QrBox('${i!.host.offer}', size: 270)),
            const SizedBox(height: 16),
            Text(l.orType, textAlign: TextAlign.center, style: TextStyle(color: context.colors.onSurfaceVariant)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: SelectableText('${i.host.code}',
                  style: context.texts.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700, letterSpacing: 1.5, color: context.colors.primary, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
            const SizedBox(height: 10),
            Text(
                [
                  if (i.nearby) l.viaWifi,
                  if (i.online) l.viaInternet,
                  if (i.overBluetooth) l.viaBluetooth,
                  if (_nfc) l.viaNfc,
                  l.expiresIn(formatWait(_until.difference(DateTime.now()).isNegative ? Duration.zero : _until.difference(DateTime.now()))),
                ].join('  ·  '),
                textAlign: TextAlign.center,
                style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
            if (_nfc)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(l.nfcTapHint, textAlign: TextAlign.center, style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
              ),
            _BluetoothHint(i.bluetooth.status, onRetry: _again),
            // Linux chỉ tìm được máy khác chứ không phát được cho máy khác tìm.
            if (Bluetooth.shared case Bluetooth(canJoin: true, canHost: false))
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(l.bluetoothJoinOnly, textAlign: TextAlign.center, style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
              ),
            const SizedBox(height: 20),
            if (widget.only == null)
              Section(children: [
                SwitchListTile(
                    secondary: const Icon(Icons.sync),
                    title: Text(l.keepInSync),
                    subtitle: Text(switch (mode) {
                      KeepInSync.existing => l.keepExisting(syncProvider(context, s.sync.provider!).$2),
                      KeepInSync.relay => l.keepRelay,
                      KeepInSync.hub => l.keepHub,
                      KeepInSync.unavailable when !i.nearby && (isDesktop || s.sync.provider == 'hub') => l.keepNeedsLan,
                      KeepInSync.unavailable => s.sync.enabled ? l.keepOwnCloud(syncProvider(context, s.sync.provider!).$2) : l.keepUnavailable,
                    }),
                    value: _keep,
                    onChanged: mode == KeepInSync.unavailable ? null : _setKeep),
              ]),
          ]),
        _Phase.confirm => _Step(icon: Icons.devices_outlined, title: l.wantsToConnect(_guest!.name), body: l.compareCode, children: [
            _Match(_guest!.code),
            _Protection(_guest!.quantumSafe, _guest!.route),
            FilledButton(onPressed: () => s.vault.withoutAutoLock(_accept), child: Text(l.codesMatch)),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: () => unawaited(_refuse()), child: Text(l.codesDiffer)),
          ]),
        _Phase.busy => _Step(icon: Icons.lock_outline, title: l.transferring, body: l.waitingOther, busy: true, children: [_TransferBar(i!.bluetooth.progress)]),
        _Phase.done => _Step(icon: Icons.check, title: l.pairDone, body: _message, children: [
            _Protection(_guest!.quantumSafe, _guest!.route),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l.done)),
          ]),
        _Phase.failed => _Step(icon: Icons.link_off, title: l.notConnected, body: _message, color: context.colors.error, children: [
            FilledButton(onPressed: _again, child: Text(l.newCode)),
          ]),
      },
    );
  }
}

class _JoinPage extends StatefulWidget {
  const _JoinPage(this.code, {this.nfc = false});
  final String code;
  final bool nfc;

  @override
  State<_JoinPage> createState() => _JoinPageState();
}

class _JoinPageState extends State<_JoinPage> {
  _Phase _phase = _Phase.opening;
  PairingClient? _client;
  BluetoothGuest? _near;
  String _host = '', _message = '';

  /// Chưa bấm đồng ý thì chưa trao gì, thử lại được bằng chính mã đó.
  bool _agreed = false;

  @override
  void initState() {
    super.initState();
    unawaited(context.services.vault.withoutAutoLock(_connect));
  }

  @override
  void dispose() {
    _client?.close();
    _near?.close();
    super.dispose();
  }

  void _show(_Phase p, [String message = '']) {
    if (mounted) {
      setState(() {
        _phase = p;
        _message = message;
      });
    }
  }

  Future<void> _connect() async {
    final s = context.services, relay = relayOf(s.settings), text = widget.code;
    _near?.close();
    // Chỉ tìm qua Bluetooth, và chỉ hỏi quyền, khi các đường mạng đều không tới.
    final near = _near = BluetoothGuest(Bluetooth.shared);
    try {
      final offer = PairingOffer.looksLike(text)
          ? PairingOffer.parse(text)
          : await PairingClient.lookup(PairingCode.parse(text), mine: await lanAddresses(), relay: relay.isEmpty ? null : relay, bluetooth: near.find);
      final client = await PairingClient.connect(offer, name: await deviceNameOf(s.settings), device: await s.vault.ownDeviceId(), bluetooth: near.find);
      if (!mounted) return client.close();
      if (client.route != PairingRoute.bluetooth) near.close();
      _client = client;
      _host = offer.name;
      _show(_Phase.confirm);
    } on Object catch (e) {
      near.close();
      if (mounted) _show(_Phase.failed, describeError(context, e));
    }
  }

  void _again() {
    _show(_Phase.opening);
    unawaited(context.services.vault.withoutAutoLock(_connect));
  }

  Future<void> _accept() async {
    final s = context.services, l = context.l10n, client = _client!;
    _agreed = true;
    _show(_Phase.busy);
    try {
      final p = await client.receive();
      final added = await receiveAccounts(s.vault, p, _host);
      // Gửi sau khi gộp, để máy kia biết bản trùng nào đã bỏ. Mục nào vừa nhận y nguyên thì khỏi gửi lại.
      final known = {for (final a in p.accounts) a.id: a.updatedAt};
      if (!p.oneWay) await client.send(PairingPayload([for (final a in s.vault.everything) if (known[a.id] != a.updatedAt) a]));
      await s.vault.rememberPaired(PairedDevice(_host, device: p.device, route: client.route, quantumSafe: client.quantumSafe, nfc: widget.nfc, sentOnly: p.oneWay));
      final lines = [l.receivedCount(added)];
      if (p.sync != null && p.password != null && acceptableConfig(p.sync!)) {
        if (s.sync.enabled) {
          lines.add(l.keepsOwnSync);
        } else {
          await s.sync.connect(p.sync!, p.password!);
          if (!mounted) return;
          await s.vault.record(Event.syncOn, syncProvider(context, p.sync!['provider']! as String).$2);
          lines.add(l.nowInSync);
        }
      }
      _show(_Phase.done, lines.join('\n'));
      unawaited(HapticFeedback.mediumImpact());
    } on Object catch (e) {
      if (mounted) _show(_Phase.failed, describeError(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, v = context.services.vault;
    return Scaffold(
      appBar: AppBar(title: Text(l.joinTitle)),
      body: switch (_phase) {
        _Phase.opening || _Phase.waiting => _Step(icon: Icons.wifi_find, title: l.searching, busy: true),
        _Phase.confirm => _Step(icon: Icons.devices_outlined, title: l.connectTo(_host), body: l.compareCodeJoin, children: [
            _Match(_client!.code),
            _Protection(_client!.quantumSafe, _client!.route),
            FilledButton(onPressed: () => v.withoutAutoLock(_accept, limit: Invitation.lifetime), child: Text(l.codesMatch)),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(l.codesDiffer)),
          ]),
        _Phase.busy => _Step(icon: Icons.lock_outline, title: l.transferring, body: l.waitingApproval, busy: true, children: [_TransferBar(_near!.progress)]),
        _Phase.done => _Step(icon: Icons.check, title: l.pairDone, body: _message, children: [
            _Protection(_client!.quantumSafe, _client!.route),
            FilledButton(onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst), child: Text(l.done)),
          ]),
        _Phase.failed => _Step(icon: Icons.link_off, title: l.notConnected, body: _message, color: context.colors.error, children: [
            if (!_agreed) ...[
              FilledButton(onPressed: _again, child: Text(l.retry)),
              const SizedBox(height: 10),
            ],
            OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(l.close)),
            if (!_agreed) _BluetoothHint(_near?.status, onRetry: _again),
          ]),
      },
    );
  }
}
