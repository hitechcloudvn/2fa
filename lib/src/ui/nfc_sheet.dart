import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/nfc.dart';
import 'add_flow.dart';
import 'common.dart';
import 'devices_page.dart';
import 'shares_page.dart';

/// Chỉ hiện con khi máy có NFC, bật hay tắt đều được.
class IfNfc extends StatefulWidget {
  const IfNfc({super.key, required this.child});
  final Widget child;

  @override
  State<IfNfc> createState() => _IfNfcState();
}

class _IfNfcState extends State<IfNfc> {
  bool _has = false;

  @override
  void initState() {
    super.initState();
    unawaited(Nfc.status().then((s) {
      if (mounted) setState(() => _has = s != NfcStatus.none);
    }));
  }

  @override
  Widget build(BuildContext context) => _has ? widget.child : const SizedBox.shrink();
}

/// Chờ một thẻ hoặc một máy đang hiện mã ghép. Null khi người dùng huỷ. [accept] loại thẻ không đúng thứ cần.
Future<String?> readTag(BuildContext context, {bool Function(String)? accept}) => _waitForTag<String>(context, title: context.l10n.nfcRead, body: context.l10n.nfcReadBody, run: () async {
      final text = await Nfc.read();
      if (text != null && accept != null && !accept(text)) throw NfcException(NfcProblem.empty);
      return text;
    });

/// Ghi [uri] vào một thẻ. True khi đã ghi và đọc lại đúng.
Future<bool> writeTag(BuildContext context, String uri) async {
  final l = context.l10n;
  var replace = false;
  return await _waitForTag<bool>(context, title: l.nfcWrite, body: l.nfcWriteBody, run: () async {
        // Người dùng vừa đồng ý ghi đè thì chỉ áp dụng cho đúng lần này.
        final now = replace;
        replace = false;
        return await Nfc.write(uri, replace: now) ? true : null;
      }, onUsed: () => replace = true) ??
      false;
}

Future<T?> _waitForTag<T>(BuildContext context, {required String title, required String body, required Future<T?> Function() run, VoidCallback? onUsed}) async {
  if (await Nfc.status() == NfcStatus.off) {
    if (context.mounted && await confirm(context, title: context.l10n.nfcOff, body: context.l10n.nfcOffBody, action: context.l10n.nearOpenSettings)) {
      await Nfc.openSettings();
    }
    return null;
  }
  if (!context.mounted) return null;
  return context.services.vault.withoutAutoLock(() => showDialog<T>(context: context, builder: (_) => _TagDialog<T>(title, body, run, onUsed)));
}

class _TagDialog<T> extends StatefulWidget {
  const _TagDialog(this.title, this.body, this.run, this.onUsed);
  final String title, body;
  final Future<T?> Function() run;
  final VoidCallback? onUsed;

  @override
  State<_TagDialog<T>> createState() => _TagDialogState<T>();
}

class _TagDialogState<T> extends State<_TagDialog<T>> {
  NfcProblem? _problem;

  @override
  void initState() {
    super.initState();
    unawaited(_wait());
  }

  @override
  void dispose() {
    unawaited(Nfc.stop());
    super.dispose();
  }

  Future<void> _wait() async {
    try {
      final r = await widget.run();
      if (!mounted || r == null) return;
      unawaited(HapticFeedback.mediumImpact());
      Navigator.pop(context, r);
    } on NfcException catch (e) {
      if (!mounted) return;
      setState(() => _problem = e.problem);
      // Lỗi nào cũng áp lại thẻ khác được ngay, riêng thẻ đang có nội dung thì phải chờ người dùng quyết.
      if (e.problem != NfcProblem.used) unawaited(_wait());
    }
  }

  void _replace() {
    widget.onUsed!();
    setState(() => _problem = null);
    unawaited(_wait());
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, p = _problem;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, spacing: 16, children: [
            Icon(Icons.nfc, size: 56, color: context.colors.primary),
            Text(widget.body, textAlign: TextAlign.center),
            if (p != null)
              Semantics(
                liveRegion: true,
                child: Text(
                    switch (p) {
                      NfcProblem.empty => l.nfcEmpty,
                      NfcProblem.used => l.nfcUsed,
                      NfcProblem.locked => l.nfcLocked,
                      NfcProblem.small => l.nfcSmall,
                      NfcProblem.failed => l.nfcFailed,
                    },
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.colors.error)),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        if (p == NfcProblem.used) FilledButton(onPressed: _replace, child: Text(l.nfcReplace)),
      ],
    );
  }
}

/// Đọc một thẻ rồi làm việc phù hợp với nội dung.
Future<void> tagAndAdd(BuildContext context) async {
  final text = await readTag(context);
  if (text != null && context.mounted) await openTagText(context, text);
}

/// Nội dung từ thẻ NFC hoặc từ liên kết `htc2fa://`. Ai cũng dán được thẻ, nên không việc nào được tự làm: tài khoản
/// phải xem lại, ghép máy phải hỏi trước, xác nhận chính chủ rồi so sáu số như khi quét mã QR.
Future<void> openTagText(BuildContext context, String text) async {
  final l = context.l10n;
  if (RecoveryShare.looksLike(text)) return context.push<void>(JoinSharesPage(first: text));
  if (!PairingOffer.looksLike(text)) return addFromText(context, text, review: true);
  final PairingOffer offer;
  try {
    offer = PairingOffer.parse(text);
  } on FormatException catch (e) {
    return context.toast(e.message);
  }
  if (!await confirm(context, title: l.tapToPair(offer.name), body: l.tapToPairBody, action: l.connect) || !context.mounted) return;
  await joinDevice(context, code: text, nfc: true);
}
