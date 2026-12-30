import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../data/activity.dart';
import '../data/pairing.dart';
import '../data/settings.dart';
import '../platform/bridge.dart';
import 'account_menu.dart';
import 'add_flow.dart';
import 'common.dart';
import 'sync_page.dart';

String relayOf(Settings s) => s.relayUrl ?? defaultRelay;

/// Mở lời mời ở máy này. Có [only] thì chỉ gửi các tài khoản đó sang. Trả về true nếu đã xong.
Future<bool> inviteDevice(BuildContext context, {List<Account>? only}) async =>
    await reauthenticate(context) && context.mounted && (await context.push<bool>(_InvitePage(only: only)) ?? false);

/// Vào máy kia bằng nội dung mã QR hoặc mã gõ tay. Không có [code] thì hỏi người dùng.
Future<void> joinDevice(BuildContext context, {String? code}) async {
  // Ghép máy là trao mọi khoá cho máy kia, nên phải chắc là chính chủ.
  if (!await reauthenticate(context) || !context.mounted) return;
  final text = code ?? await showDialog<String>(context: context, builder: (_) => const _CodeDialog());
  if (text != null && context.mounted) await context.push<void>(_JoinPage(text));
}

/// Kết nối các máy của người dùng với nhau.
class DevicesPage extends StatelessWidget {
  const DevicesPage({super.key});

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
          final relay = relayOf(s.settings), provider = s.sync.provider;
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
    if (text != null && mounted) Navigator.pop(context, text);
  }

  void _submit() {
    final text = _field.text.trim();
    try {
      if (!PairingOffer.looksLike(text)) PairingCode.parse(text);
      Navigator.pop(context, text);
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
    _keep = widget.only == null && keepInSyncMode(s.sync, relayOf(s.settings)) == KeepInSync.existing;
    await _invitation?.close();
    _invitation = null;
    try {
      final i = await Invitation.open(relayOf(s.settings));
      if (!mounted) return await i.close();
      _invitation = i;
      _until = DateTime.now().add(Invitation.lifetime);
      _clock?.cancel();
      _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
      _show(_Phase.waiting);
      final guest = await i.host.waitForGuest(Invitation.lifetime);
      _clock?.cancel();
      if (!mounted || _invitation != i) return;
      _guest = guest;
      guest == null ? _show(_Phase.failed, context.l10n.inviteExpired) : _show(_Phase.confirm);
    } on Object catch (e) {
      if (mounted) _show(_Phase.failed, describeError(context, e));
    }
  }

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
        // Giữ đường truyền mở tới khi máy kia đọc xong gói cuối.
        await Future<void>.delayed(const Duration(seconds: 3));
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
      final theirs = await guest.exchange(PairingPayload(s.vault.everything, sync: config, password: config == null ? null : s.backup.password));
      final added = await receiveAccounts(s.vault, theirs, guest.name, host: true);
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
    final s = context.services, l = context.l10n, i = _invitation, mode = keepInSyncMode(s.sync, relayOf(s.settings));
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
                  l.expiresIn(formatWait(_until.difference(DateTime.now()).isNegative ? Duration.zero : _until.difference(DateTime.now()))),
                ].join('  ·  '),
                textAlign: TextAlign.center,
                style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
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
                      KeepInSync.unavailable => s.sync.enabled ? l.keepOwnCloud(syncProvider(context, s.sync.provider!).$2) : l.keepUnavailable,
                    }),
                    value: _keep,
                    onChanged: mode == KeepInSync.unavailable ? null : _setKeep),
              ]),
          ]),
        _Phase.confirm => _Step(icon: Icons.devices_outlined, title: l.wantsToConnect(_guest!.name), body: l.compareCode, children: [
            _Match(_guest!.code),
            FilledButton(onPressed: () => s.vault.withoutAutoLock(_accept), child: Text(l.codesMatch)),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: () => unawaited(_refuse()), child: Text(l.codesDiffer)),
          ]),
        _Phase.busy => _Step(icon: Icons.lock_outline, title: l.transferring, body: l.waitingOther, busy: true),
        _Phase.done => _Step(icon: Icons.check, title: l.pairDone, body: _message, children: [
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l.done)),
          ]),
        _Phase.failed => _Step(icon: Icons.link_off, title: l.notConnected, body: _message, color: context.colors.error, children: [
            FilledButton(
                onPressed: () {
                  _show(_Phase.opening);
                  unawaited(s.vault.withoutAutoLock(_open, limit: Invitation.lifetime));
                },
                child: Text(l.newCode)),
          ]),
      },
    );
  }
}

class _JoinPage extends StatefulWidget {
  const _JoinPage(this.code);
  final String code;

  @override
  State<_JoinPage> createState() => _JoinPageState();
}

class _JoinPageState extends State<_JoinPage> {
  _Phase _phase = _Phase.opening;
  PairingClient? _client;
  String _host = '', _message = '';

  @override
  void initState() {
    super.initState();
    unawaited(context.services.vault.withoutAutoLock(_connect));
  }

  @override
  void dispose() {
    _client?.close();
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
    final relay = relayOf(context.services.settings), text = widget.code;
    try {
      final offer = PairingOffer.looksLike(text)
          ? PairingOffer.parse(text)
          : await PairingClient.lookup(PairingCode.parse(text), mine: await lanAddresses(), relay: relay.isEmpty ? null : relay);
      final client = await PairingClient.connect(offer, name: deviceName());
      if (!mounted) return client.close();
      _client = client;
      _host = offer.name;
      _show(_Phase.confirm);
    } on Object catch (e) {
      if (mounted) _show(_Phase.failed, describeError(context, e));
    }
  }

  Future<void> _accept() async {
    final s = context.services, l = context.l10n, client = _client!;
    _show(_Phase.busy);
    try {
      final p = await client.receive();
      final added = await receiveAccounts(s.vault, p, _host);
      // Gửi sau khi gộp, để máy kia biết bản trùng nào đã bỏ. Mục nào vừa nhận y nguyên thì khỏi gửi lại.
      final known = {for (final a in p.accounts) a.id: a.updatedAt};
      if (!p.oneWay) await client.send(PairingPayload([for (final a in s.vault.everything) if (known[a.id] != a.updatedAt) a]));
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
            FilledButton(onPressed: () => v.withoutAutoLock(_accept, limit: Invitation.lifetime), child: Text(l.codesMatch)),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(l.codesDiffer)),
          ]),
        _Phase.busy => _Step(icon: Icons.lock_outline, title: l.transferring, body: l.waitingApproval, busy: true),
        _Phase.done => _Step(icon: Icons.check, title: l.pairDone, body: _message, children: [
            FilledButton(onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst), child: Text(l.done)),
          ]),
        _Phase.failed => _Step(icon: Icons.link_off, title: l.notConnected, body: _message, color: context.colors.error, children: [
            FilledButton(onPressed: () => Navigator.pop(context), child: Text(l.close)),
          ]),
      },
    );
  }
}
