import 'dart:async';
import 'dart:convert';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../data/activity.dart';
import '../data/print_sheet.dart';
import '../platform/bridge.dart';
import 'account_menu.dart';
import 'add_flow.dart';
import 'common.dart';
import 'nfc_sheet.dart';

/// Chia mật khẩu sao lưu thành nhiều mảnh.
class SharesPage extends StatefulWidget {
  const SharesPage({super.key});

  @override
  State<SharesPage> createState() => _SharesPageState();
}

class _SharesPageState extends State<SharesPage> {
  (int, int) _plan = (3, 2);
  List<RecoveryShare>? _shares;

  Future<void> _make() async {
    final s = context.services;
    final (total, need) = _plan;
    setState(() => _shares = splitPassword(s.backup.password!, total: total, need: need));
    await s.vault.record(Event.sharesMade, '$need/$total');
  }

  Future<void> _print(RecoveryShare share) async {
    final s = context.services, l = context.l10n;
    final html = buildSharePage(share, title: l.shareTitle(share.index, _shares!.length), help: l.sharePrintHelp(share.need));
    if (await s.vault.withoutAutoLock(() => s.device.saveFile('htc2fa-${share.index}.html', utf8.encode(html))) && mounted) {
      context.toast(l.exported);
    }
  }

  Future<void> _toTag(RecoveryShare share) async {
    if (await writeTag(context, share.uri) && mounted) context.toast(context.l10n.nfcWritten(share.index));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, shares = _shares, s = context.services;
    return Scaffold(
      appBar: AppBar(title: Text(l.shares)),
      body: PageBody(children: [
        if (shares == null) ...[
          Section(title: l.sharesPlan, footer: l.sharesHelp, children: [
            RadioGroup<(int, int)>(
              groupValue: _plan,
              onChanged: (p) => setState(() => _plan = p!),
              child: Column(children: [
                for (final p in const [(3, 2), (5, 3), (2, 2), (7, 4)])
                  RadioListTile(value: p, title: Text(l.sharesOption(p.$1, p.$2))),
              ]),
            ),
          ]),
          FilledButton.icon(onPressed: _make, icon: const Icon(Icons.extension_outlined), label: Text(l.sharesMake)),
        ] else ...[
          Padding(padding: const EdgeInsets.fromLTRB(6, 0, 6, 16), child: Text(l.sharesOnce(shares.first.need))),
          for (final x in shares)
            Section(title: l.shareTitle(x.index, shares.length), children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(spacing: 16, children: [
                  QrBox(x.uri, size: 132),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                      SelectableText(x.text, style: context.texts.bodySmall?.copyWith(height: 1.5)),
                      Wrap(children: [
                        IconButton(
                            tooltip: l.copy,
                            icon: const Icon(Icons.copy, size: 20),
                            onPressed: () {
                              unawaited(copyCode(s.settings, x.text));
                              context.toast(l.copied);
                            }),
                        IconButton(tooltip: l.printOne, icon: const Icon(Icons.print_outlined, size: 20), onPressed: () => unawaited(_print(x))),
                        IfNfc(child: IconButton(tooltip: l.nfcWrite, icon: const Icon(Icons.nfc, size: 20), onPressed: () => unawaited(_toTag(x)))),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ]),
          FilledButton(onPressed: () => Navigator.pop(context), child: Text(l.done)),
        ],
      ]),
    );
  }
}

/// Ghép các mảnh để lấy lại mật khẩu sao lưu. Dùng được cả khi chưa có kho.
class JoinSharesPage extends StatefulWidget {
  const JoinSharesPage({super.key, this.first});

  /// Mảnh vừa đọc từ thẻ NFC, thêm sẵn khi mở trang.
  final String? first;

  @override
  State<JoinSharesPage> createState() => _JoinSharesPageState();
}

class _JoinSharesPageState extends State<JoinSharesPage> {
  final _field = TextEditingController(), _shares = <RecoveryShare>[];
  String? _error, _password;

  @override
  void initState() {
    super.initState();
    if (widget.first case final text?) _add(text);
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _add(String text) {
    setState(() {
      _error = null;
      try {
        final s = RecoveryShare.parse(text), first = _shares.firstOrNull;
        if (_shares.any((x) => x.text == s.text)) return _field.clear();
        if (first != null && first.setId != s.setId) joinShares([first, s]);
        _shares.add(s);
        _field.clear();
        if (_shares.length >= s.need) _password = joinShares(_shares);
      } on FormatException catch (e) {
        _error = e.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, s = context.services;
    return Scaffold(
      appBar: AppBar(title: Text(l.sharesJoin)),
      body: PageBody(children: [
        if (_password == null) ...[
          Padding(padding: const EdgeInsets.fromLTRB(6, 0, 6, 16), child: Text(l.sharesJoinHelp)),
          TextField(
              controller: _field,
              minLines: 2,
              maxLines: 5,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(labelText: l.shareText, hintText: 'HTCS-…', errorText: _error, errorMaxLines: 3)),
          const SizedBox(height: 12),
          Row(spacing: 10, children: [
            Expanded(child: FilledButton(onPressed: () => _add(_field.text), child: Text(l.add))),
            if (canScanCamera)
              Expanded(
                child: OutlinedButton.icon(
                    onPressed: () async {
                      final text = await scanText(context, RecoveryShare.looksLike);
                      if (text != null && mounted) _add(text);
                    },
                    icon: const Icon(Icons.qr_code_scanner),
                    label: Text(l.scanQr)),
              ),
          ]),
          IfNfc(
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: OutlinedButton.icon(
                  onPressed: () async {
                    final text = await readTag(context, accept: RecoveryShare.looksLike);
                    if (text != null && mounted) _add(text);
                  },
                  icon: const Icon(Icons.nfc),
                  label: Text(l.nfcRead)),
            ),
          ),
          if (_shares.isNotEmpty) ...[
            const SizedBox(height: 24),
            LinearProgressIndicator(value: _shares.length / _shares.first.need, borderRadius: BorderRadius.circular(8), minHeight: 8),
            const SizedBox(height: 10),
            Text(l.sharesProgress(_shares.length, _shares.first.need), textAlign: TextAlign.center),
          ],
        ] else ...[
          Section(title: l.sharesFound, footer: l.sharesFoundHelp, children: [
            ListTile(
              title: SelectableText(_password!, style: context.texts.titleMedium),
              trailing: IconButton(
                  tooltip: l.copy,
                  icon: const Icon(Icons.copy),
                  onPressed: () {
                    unawaited(copyCode(s.settings, _password!));
                    context.toast(l.copied);
                  }),
            ),
          ]),
          FilledButton(onPressed: () => Navigator.pop(context), child: Text(l.done)),
        ],
      ]),
    );
  }
}
