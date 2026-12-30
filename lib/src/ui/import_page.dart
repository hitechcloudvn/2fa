import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../platform/bridge.dart';
import 'add_flow.dart';
import '../data/activity.dart';
import 'common.dart';
import 'review_page.dart';
import 'service_icon.dart';

/// Đọc một tệp, hỏi mật khẩu nếu cần, rồi mở trang xem lại.
Future<void> importFile(BuildContext context, Uint8List bytes) async {
  final l = context.l10n, v = context.services.vault;
  ImportResult? result;
  try {
    try {
      result = await importBytes(bytes);
    } on PasswordRequired catch (e) {
      if (!context.mounted) return;
      final password = await askPassword(context, title: l.unlockFile(e.source), body: l.unlockFileBody, abandonable: true, check: (p) async {
        try {
          result = await importBytes(bytes, password: p);
          return null;
        } on WrongPasswordException {
          return l.wrongPassword;
        } on FormatException catch (e) {
          return e.message;
        }
      });
      if (password == null) return;
    }
  } on Object catch (e) {
    if (context.mounted) context.toast(describeError(context, e));
    return;
  }
  final r = result!;
  if (!context.mounted) return;
  if (r.source == 'HiTechCloud 2FA') {
    // Bản sao lưu của chính ứng dụng mang mã định danh nên gộp thẳng, không sợ nhân đôi.
    if (!await confirm(context, title: l.restoreTitle, body: l.restoreBody(r.accounts.length), action: l.restore)) return;
    await v.restore(r.accounts);
    await v.record(Event.restored, r.accounts.length);
    if (!context.mounted) return;
    context.toast(l.restored(r.accounts.length));
    Navigator.of(context).popUntil((r) => r.isFirst);
    return;
  }
  if (r.accounts.isEmpty && r.errors.isEmpty) return context.toast(l.nothingToAdd);
  await context.push<void>(ReviewPage(accounts: r.accounts, source: r.source, errors: r.errors));
}

class ImportPage extends StatelessWidget {
  const ImportPage({super.key});

  Future<void> _pick(BuildContext context) async {
    final s = context.services;
    final bytes = await s.vault.withoutAutoLock(() => s.device.pickFile());
    if (bytes != null && context.mounted) await importFile(context, bytes);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final sources = <(String, String, String)>[
      ('Google Authenticator', 'google', l.howGoogle),
      ('Microsoft Authenticator', 'letter', l.howMicrosoft),
      ('Aegis', 'letter', l.howAegis),
      ('2FAS', 'letter', l.how2fas),
      ('Ente Auth', 'letter', l.howEnte),
      ('Bitwarden', 'bitwarden', l.howBitwarden),
      ('Proton Authenticator', 'proton', l.howProton),
      ('LastPass Authenticator', 'lastpass', l.howLastPass),
      ('Authy', 'letter', l.howAuthy),
      ('Apple Passwords, 1Password, KeePassXC', 'apple', l.howCsv),
      ('Stratum, andOTP, FreeOTP+, Raivo', 'letter', l.howOthers),
      ('Steam Guard', 'steam', l.howSteam),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(l.importTitle)),
      body: PageBody(children: [
        FilledButton.icon(onPressed: () => _pick(context), icon: const Icon(Icons.folder_open), label: Text(l.chooseFile)),
        const SizedBox(height: 10),
        Row(spacing: 10, children: [
          if (canScanCamera)
            Expanded(
              child: OutlinedButton.icon(
                  onPressed: () => scanAndAdd(context), icon: const Icon(Icons.qr_code_scanner), label: Text(l.scanQrShort)),
            ),
          Expanded(
            child: OutlinedButton.icon(
                onPressed: () => imageAndAdd(context), icon: const Icon(Icons.image_outlined), label: Text(l.qrImageShort)),
          ),
        ]),
        const SizedBox(height: 12),
        Text(l.importAutoDetect, style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
        const SizedBox(height: 22),
        Section(title: l.howToTitle, children: [
          for (final (name, icon, how) in sources)
            ExpansionTile(
              leading: ServiceIcon(issuer: name, icon: icon, size: 36),
              title: Text(name),
              shape: const Border(),
              childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(how, style: const TextStyle(height: 1.5))],
            ),
        ]),
      ]),
    );
  }
}
