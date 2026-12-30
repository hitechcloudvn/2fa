import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:simple_icons/simple_icons.dart';

import '../data/oauth_apps.dart';
import '../data/sync.dart';
import '../platform/bridge.dart';
import '../data/activity.dart';
import 'backup_page.dart';
import 'common.dart';
import 'devices_page.dart';
import 'history_page.dart';
import 'kit_page.dart';
import 'shares_page.dart';
import 'sync_details_page.dart';

class _Provider {
  const _Provider(this.id, this.name, this.icon, {this.oauth = false});
  final String id, name;
  final IconData icon;
  final bool oauth;
}

const _providers = [
  _Provider('google', 'Google Drive', SimpleIcons.googledrive, oauth: true),
  _Provider('onedrive', 'Microsoft OneDrive', Icons.cloud_outlined, oauth: true),
  _Provider('dropbox', 'Dropbox', SimpleIcons.dropbox, oauth: true),
  _Provider('webdav', 'WebDAV / Nextcloud', SimpleIcons.nextcloud),
  _Provider('s3', 'S3 / Object Storage', Icons.storage_outlined),
  _Provider('folder', '', Icons.folder_outlined),
];

/// Hai kiểu chỉ thiết lập được khi ghép máy.
const _pairedProviders = [
  _Provider('relay', '', Icons.hub_outlined),
  _Provider('hub', '', Icons.computer),
];

(IconData, String) syncProvider(BuildContext context, String id) {
  final p = [..._providers, ..._pairedProviders].firstWhere((p) => p.id == id), l = context.l10n;
  return (p.icon, switch (id) { 'folder' => l.localFolder, 'relay' => l.syncRelay, 'hub' => l.syncHub, _ => p.name });
}

/// Hỏi thông tin máy chủ [provider]. Có [initial] là đang sửa: ô mật khẩu để trống thì giữ mật khẩu cũ.
Future<Map<String, Object?>?> askServer(BuildContext context, String provider, {Map<String, Object?>? initial}) =>
    showDialog<Map<String, Object?>>(
        context: context, builder: (_) => _ServerDialog(_providers.firstWhere((p) => p.id == provider), initial: initial));

/// Đồng bộ thử với [config], được thì mới lưu lại. Trả về false nếu người dùng bỏ giữa chừng.
Future<bool> connectSync(BuildContext context, Map<String, Object?> config, String password) async {
  final s = context.services, l = context.l10n;
  try {
    await s.sync.connect(config, password);
    return true;
  } on WrongPasswordException {
    // Nơi lưu đã có dữ liệu từ thiết bị khác, khoá bằng mật khẩu khác.
    if (!context.mounted) return false;
    return await askPassword(context, title: l.existingCloudTitle, body: l.existingCloudBody, check: (p) async {
          try {
            await s.sync.connect(config, p);
            return null;
          } on WrongPasswordException {
            return l.wrongPassword;
          } on Exception catch (e) {
            return '$e';
          }
        }) !=
        null;
  }
}

/// Đặt mật khẩu sao lưu mới. Không hỏi mật khẩu cũ, vì đây cũng là lối ra cho người đã quên.
Future<void> changeBackupPassword(BuildContext context) async {
  final s = context.services, l = context.l10n;
  if (!await reauthenticate(context) || !context.mounted) return;
  final p = await askPassword(context, title: l.changeBackupPassword, body: l.changeBackupPasswordBody, create: true);
  if (p == null) return;
  try {
    await s.sync.changePassword(p);
    s.backup.remembered();
    await s.vault.record(Event.backupPassword);
    await s.backup.run();
    if (context.mounted) context.toast(l.saved);
  } on Object catch (e) {
    if (context.mounted) context.toast(describeError(context, e));
  }
}

/// Sao lưu tự động và đồng bộ đám mây.
class SyncPage extends StatefulWidget {
  const SyncPage({super.key});

  @override
  State<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends State<SyncPage> {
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

  /// Bảo đảm đã có mật khẩu sao lưu.
  Future<String?> _password() async {
    final current = context.services.backup.password;
    if (current != null) return current;
    final l = context.l10n;
    return askPassword(context, title: l.createBackupPassword, body: l.backupPasswordBody, create: true);
  }

  // Mọi thao tác quyết định dữ liệu đi đâu, khoá bằng gì đều hỏi lại người dùng: ai mượn được máy đang
  // mở mà trỏ đồng bộ về máy chủ của họ thì lấy được mọi khoá.

  Future<void> _connect(_Provider p) => _guard(() async {
        if (!await reauthenticate(context) || !mounted) return;
        final s = context.services, l = context.l10n;
        Map<String, Object?>? config;
        if (p.oauth) {
          final password = await _password();
          if (password == null) return;
          final token = await s.vault.withoutAutoLock(() => signIn(p.id, s.device, donePage: l.signedIn),
              limit: const Duration(minutes: 5));
          config = {'provider': p.id, 'token': token.toJson()};
          await _finish(config, password);
          return;
        }
        if (p.id == 'folder') {
          final path = await s.vault.withoutAutoLock(s.device.pickFolder);
          if (path == null) return;
          config = {'provider': 'folder', 'path': path};
        } else {
          config = await showDialog<Map<String, Object?>>(context: context, builder: (_) => _ServerDialog(p));
        }
        if (config == null || !mounted) return;
        final password = await _password();
        if (password != null) await _finish(config, password);
      });

  Future<void> _finish(Map<String, Object?> config, String password) async {
    if (!await connectSync(context, config, password) || !mounted) return;
    final s = context.services, l = context.l10n;
    final (_, name) = syncProvider(context, config['provider']! as String);
    await s.vault.record(Event.syncOn, name);
    if (mounted) context.toast(l.connected);
  }

  Future<void> _toggleBackup(bool on) => _guard(() async {
        if (!await reauthenticate(context) || !mounted) return;
        final s = context.services, l = context.l10n;
        if (on) {
          final p = await _password();
          if (p == null) return;
          await s.sync.changePassword(p);
          s.backup.remembered();
          await s.backup.run();
        } else if (s.sync.enabled) {
          context.toast(l.backupNeededForSync);
        } else {
          await s.sync.clearPassword();
        }
      });

  @override
  Widget build(BuildContext context) {
    final s = context.services, l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.syncTitle),
        bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(3), child: LinearProgressIndicator()) : null,
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([s.vault, s.sync, s.settings, s.backup.error]),
        builder: (context, _) {
          final current = s.sync.provider;
          return PageBody(children: [
            Section(title: l.autoBackup, footer: l.autoBackupFooter, children: [
              SwitchListTile(
                  title: Text(l.autoBackup), subtitle: Text(l.autoBackupBody), value: s.backup.enabled, onChanged: _busy ? null : _toggleBackup),
              if (s.backup.enabled) ...[
                ListTile(
                  title: Text(l.backupNow),
                  subtitle: Text(s.backup.error.value != null
                      ? l.backupFailed(describeError(context, s.backup.error.value!))
                      : s.settings.lastBackup == 0
                      ? l.neverBackedUp
                      : l.lastBackup(formatTime(context, DateTime.fromMillisecondsSinceEpoch(s.settings.lastBackup)))),
                  leading: const Icon(Icons.save_outlined),
                  onTap: () => _guard(() async {
                    await s.backup.run();
                    if (context.mounted) context.toast(l.backedUp);
                  }),
                ),
                if (isDesktop)
                  ListTile(
                    title: Text(l.backupFolder),
                    subtitle: Text(s.backup.folder.path),
                    leading: const Icon(Icons.folder_outlined),
                    onTap: () => _guard(() async {
                      if (!await reauthenticate(context)) return;
                      final path = await s.vault.withoutAutoLock(s.device.pickFolder);
                      if (path == null) return;
                      s.settings.backupFolder = path;
                      await s.backup.run();
                    }),
                  ),
                ListTile(
                    title: Text(l.history),
                    subtitle: Text(l.historyBody),
                    leading: const Icon(Icons.history),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(const HistoryPage())),
                ListTile(
                    title: Text(l.bakOptions),
                    subtitle: Text(l.bakOptionsBody),
                    leading: const Icon(Icons.tune),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(const BackupOptionsPage())),
                ListTile(
                    title: Text(l.kitTitle),
                    subtitle: Text(l.kitBody),
                    leading: const Icon(Icons.medical_information_outlined),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(const KitPage())),
                ListTile(
                    title: Text(l.shares),
                    subtitle: Text(l.sharesBody),
                    leading: const Icon(Icons.extension_outlined),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      if (await reauthenticate(context) && context.mounted) await context.push<void>(const SharesPage());
                    }),
                ListTile(title: Text(l.changeBackupPassword), leading: const Icon(Icons.key_outlined), onTap: () => _guard(() => changeBackupPassword(context))),
              ],
            ]),
            if (s.sync.enabled)
              Section(title: l.cloudSync, footer: l.syncPrivacy, children: [
                ListTile(
                  leading: Icon(syncProvider(context, current!).$1, color: context.colors.primary),
                  title: Text(syncProvider(context, current).$2),
                  subtitle: Text(switch (s.sync.state) {
                    SyncState.running => l.syncing,
                    SyncState.failed => describeError(context, s.sync.error!),
                    SyncState.idle => s.sync.paused ? l.synPaused : s.sync.lastSync == null ? l.waiting : l.lastSync(formatTime(context, s.sync.lastSync!)),
                  }),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(const SyncDetailsPage()),
                ),
                ListTile(
                    leading: const Icon(Icons.sync),
                    title: Text(l.syncNow),
                    enabled: s.sync.state != SyncState.running,
                    onTap: () => unawaited(s.sync.run())),
                ListTile(
                  leading: Icon(Icons.link_off, color: context.colors.error),
                  title: Text(l.disconnect, style: TextStyle(color: context.colors.error)),
                  onTap: () async {
                    if (await confirm(context, title: l.disconnect, body: l.disconnectBody, action: l.disconnect, danger: true) &&
                        context.mounted &&
                        await reauthenticate(context)) {
                      await s.sync.disconnect();
                      await s.vault.record(Event.syncOff);
                    }
                  },
                ),
              ])
            else
              Section(title: l.cloudSync, footer: l.syncPrivacy, children: [
                ListTile(
                    leading: const Icon(Icons.devices_outlined),
                    title: Text(l.pairTitle),
                    subtitle: Text(l.pairHint),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(const DevicesPage())),
                for (final p in _providers)
                  if (p.id != 'folder' || isDesktop)
                    ListTile(
                      leading: Icon(p.icon),
                      title: Text(p.id == 'folder' ? l.localFolder : p.name),
                      subtitle: p.id == 'folder'
                          ? Text(l.localFolderBody)
                          : p.oauth && oauthConfig(p.id) == null
                              ? Text(l.notConfigured)
                              : null,
                      enabled: !_busy && (!p.oauth || oauthConfig(p.id) != null),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _connect(p),
                    ),
              ]),
          ]);
        },
      ),
    );
  }
}

/// Địa chỉ điền sẵn. Phần viết HOA là chỗ người dùng phải thay.
const _davPresets = [
  ('Nextcloud', 'https://CLOUD.EXAMPLE.COM/remote.php/dav/files/USER/2FA', ''),
  ('ownCloud', 'https://CLOUD.EXAMPLE.COM/remote.php/webdav/2FA', ''),
  ('Koofr', 'https://app.koofr.net/dav/Koofr/2FA', ''),
  ('pCloud US', 'https://webdav.pcloud.com/2FA', ''),
  ('pCloud EU', 'https://ewebdav.pcloud.com/2FA', ''),
  ('Yandex Disk', 'https://webdav.yandex.com/2FA', ''),
  ('Synology', 'https://NAS.EXAMPLE.COM:5006/home/2FA', ''),
];
const _s3Presets = [
  ('AWS S3', 'https://s3.ap-southeast-1.amazonaws.com', 'ap-southeast-1'),
  ('Cloudflare R2', 'https://ACCOUNT.r2.cloudflarestorage.com', 'auto'),
  ('Backblaze B2', 'https://s3.us-west-004.backblazeb2.com', 'us-west-004'),
  ('Wasabi', 'https://s3.ap-southeast-1.wasabisys.com', 'ap-southeast-1'),
  ('DigitalOcean', 'https://sgp1.digitaloceanspaces.com', 'sgp1'),
  ('MinIO', 'https://MINIO.EXAMPLE.COM:9000', 'us-east-1'),
];

/// Nhập thông tin máy chủ WebDAV hoặc S3.
class _ServerDialog extends StatefulWidget {
  const _ServerDialog(this.provider, {this.initial});
  final _Provider provider;
  final Map<String, Object?>? initial;

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  final _form = GlobalKey<FormState>();
  final _values = <String, TextEditingController>{};
  bool _testing = false;

  /// Kết quả lần thử gần nhất: chữ, và có phải lỗi không.
  (String, bool)? _result;

  Map<String, Object?> get _config => {
        'provider': widget.provider.id,
        for (final e in _values.entries)
          e.key: !_isSecret(e.key) ? e.value.text.trim() : (e.value.text.isEmpty ? (widget.initial?[e.key]) : e.value.text),
      };

  static bool _isSecret(String key) => key == 'password' || key == 'secretKey';

  Future<void> _test() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _testing = true;
      _result = null;
    });
    final l = context.l10n;
    (String, bool) result;
    try {
      result = (await context.services.sync.test(_config) ? l.synTestFound : l.synTestOk, false);
    } on Object catch (e) {
      if (!mounted) return;
      result = (describeError(context, e), true);
    }
    if (mounted) {
      setState(() {
        _testing = false;
        _result = result;
      });
    }
  }

  @override
  void dispose() {
    for (final c in _values.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Chỉ cho HTTP thường với máy trong mạng nội bộ, vì mật khẩu máy chủ được gửi kèm.
  String? _checkUrl(String? s) {
    final l = context.l10n, u = Uri.tryParse(s!.trim());
    if (u == null || u.host.isEmpty) return l.urlInvalid;
    if (u.scheme == 'https') return null;
    return u.scheme == 'http' && isPrivateHost(u.host) ? null : l.httpsRequired;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, dav = widget.provider.id == 'webdav';
    Widget field(String key, String label, {String? hint, String? help, bool secret = false, bool optional = false, bool url = false}) {
      final c = _values.putIfAbsent(key, () => TextEditingController(text: secret ? null : widget.initial?[key] as String?)), keep = secret && widget.initial != null;
      return TextFormField(
        controller: c,
        obscureText: secret,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: url ? TextInputType.url : null,
        decoration: InputDecoration(labelText: label, hintText: hint, helperText: keep ? l.synKeepSecret : help, helperMaxLines: 3),
        validator: (s) => url ? _checkUrl(s) : (!optional && !keep && s!.trim().isEmpty ? l.required : null),
      );
    }

    return AlertDialog(
      title: Text(widget.provider.name),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
              const SizedBox(),
              Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                Text(l.commonServers, style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
                Wrap(spacing: 6, runSpacing: 2, children: [
                  for (final (name, url, region) in dav ? _davPresets : _s3Presets)
                    ActionChip(
                        label: Text(name),
                        onPressed: () {
                          _values[dav ? 'url' : 'endpoint']!.text = url;
                          _values['region']?.text = region;
                        }),
                ]),
              ]),
              if (dav) ...[
                field('url', l.webdavUrl, hint: 'https://cloud.congty.vn/remote.php/dav/files/ten/2FA', url: true),
                field('user', l.username),
                field('password', l.password, secret: true, help: l.appPasswordHelp),
              ] else ...[
                field('endpoint', 'Endpoint', hint: 'https://s3.example.com', url: true),
                field('bucket', 'Bucket'),
                field('accessKey', 'Access key'),
                field('secretKey', 'Secret key', secret: true),
                field('region', l.regionOptional, hint: 'us-east-1', optional: true),
                field('prefix', l.prefixOptional, optional: true),
              ],
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                    onPressed: _testing ? null : _test,
                    icon: _testing ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.network_check, size: 18),
                    label: Text(l.synTest)),
              ),
              if (_result case (final text, final bad))
                Align(alignment: AlignmentDirectional.centerStart, child: Text(text, style: TextStyle(color: bad ? context.colors.error : context.colors.primary))),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(context, _config);
          },
          child: Text(widget.initial == null ? l.connect : l.save),
        ),
      ],
    );
  }
}
