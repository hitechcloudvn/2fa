import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../platform/bridge.dart';
import 'add_flow.dart';
import 'backup_page.dart';
import 'common.dart';
import 'review_page.dart';
import 'service_icon.dart';

/// Đọc một tệp, hỏi mật khẩu nếu cần. Trả về null nếu người dùng bỏ, ném lỗi nếu không đọc được.
Future<ImportResult?> _read(BuildContext context, Uint8List bytes, [String name = '']) async {
  final l = context.l10n;
  try {
    return await importBytes(bytes);
  } on PasswordRequired catch (e) {
    if (!context.mounted) return null;
    ImportResult? result;
    final password = await askPassword(context, title: l.unlockFile(name.isEmpty ? e.source : '$name (${e.source})'), body: l.unlockFileBody, abandonable: true, check: (p) async {
      try {
        result = await importBytes(bytes, password: p);
        return null;
      } on WrongPasswordException {
        return l.wrongPassword;
      } on FormatException catch (e) {
        return e.message;
      }
    });
    return password == null ? null : result;
  }
}

/// Đọc một tệp rồi mở trang xem lại.
Future<void> importFile(BuildContext context, Uint8List bytes) async {
  final l = context.l10n;
  final ImportResult? r;
  try {
    r = await _read(context, bytes);
  } on Object catch (e) {
    if (context.mounted) context.toast(describeError(context, e));
    return;
  }
  if (r == null || !context.mounted) return;
  // Bản sao lưu của chính ứng dụng mang mã định danh nên so được từng mục với dữ liệu đang có.
  if (r.source == 'HiTechCloud 2FA') return context.push<void>(ComparePage(r.accounts));
  if (r.accounts.isEmpty && r.errors.isEmpty) return context.toast(l.nothingToAdd);
  await context.push<void>(ReviewPage(accounts: r.accounts, source: r.source, errors: r.errors));
}

/// Nhiều tệp cùng lúc: tệp hỏng không làm hỏng cả lượt, và mọi tài khoản được xem lại một lần.
Future<void> importFiles(BuildContext context, List<(String, Uint8List)> files) async {
  if (files.length == 1) return importFile(context, files.single.$2);
  final l = context.l10n, accounts = <Account>[], errors = <String>[];
  for (final (name, bytes) in files) {
    if (!context.mounted) return;
    try {
      final r = await _read(context, bytes, name);
      // Bản sao lưu của mình có cả mục đã xoá.
      accounts.addAll([for (final a in r?.accounts ?? const <Account>[]) if (a.isActive) a]);
      errors.addAll([for (final e in r?.errors ?? const <String>[]) '$name: $e']);
    } on Object catch (e) {
      if (context.mounted) errors.add('$name: ${describeError(context, e)}');
    }
  }
  if (!context.mounted) return;
  if (accounts.isEmpty && errors.isEmpty) return context.toast(l.nothingToAdd);
  await context.push<void>(ReviewPage(accounts: accounts, source: l.impFiles(files.length), errors: errors));
}

class ImportPage extends StatelessWidget {
  const ImportPage({super.key});

  Future<void> _pick(BuildContext context) async {
    final s = context.services;
    final files = await s.vault.withoutAutoLock(s.device.pickFiles);
    if (files.isNotEmpty && context.mounted) await importFiles(context, files);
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
      ('Apple Passwords', 'apple', l.howCsv),
      ('1Password', 'letter', l.how1Password),
      ('KeePass, KeePassXC', 'letter', l.howKeePass),
      ('Proton Pass, Dashlane, Enpass, Keeper, 2FAuth', 'letter', l.howManagers),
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
        Text('${l.importAutoDetect} ${l.impMany}', style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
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
