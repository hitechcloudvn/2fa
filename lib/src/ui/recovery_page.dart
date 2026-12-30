import 'dart:async';
import 'dart:convert';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../data/activity.dart';
import '../data/print_sheet.dart';
import 'common.dart';

/// Mã dự phòng dùng một lần của một tài khoản.
class RecoveryPage extends StatelessWidget {
  const RecoveryPage({super.key, required this.id});
  final String id;

  Future<void> _add(BuildContext context, Account a) async {
    final v = context.services.vault, codes = await showDialog<List<RecoveryCode>>(context: context, builder: (_) => const _AddDialog());
    if (codes == null) return;
    final known = {for (final r in a.recovery) r.code};
    final fresh = [for (final r in codes) if (!known.contains(r.code)) r];
    if (fresh.isNotEmpty) await v.update((v.find(a.id) ?? a).copyWith(recovery: [...a.recovery, ...fresh]));
  }

  Future<void> _copyAll(BuildContext context, Account a) async {
    await copyCode(context.services.settings, [for (final r in a.recovery) if (!r.used) r.code].join('\n'));
    if (context.mounted) context.toast(context.l10n.ctCopied);
  }

  Future<void> _print(BuildContext context, Account a) async {
    final s = context.services, l = context.l10n;
    final html = buildRecoverySheet(a, title: l.recovery, help: l.recoveryHelp);
    final name = 'recovery-${foldText(a.title).replaceAll(RegExp('[^a-z0-9]+'), '-')}.html';
    if (!await s.vault.withoutAutoLock(() => s.device.saveFile(name, utf8.encode(html)))) return;
    await s.vault.record(Event.exportedPlain, 1);
    if (context.mounted) context.toast(l.ctPrinted);
  }

  Future<void> _mark(BuildContext context, Account a, int i, bool used) => context.services.vault.update(a.copyWith(
      recovery: [for (final (j, r) in a.recovery.indexed) j == i ? RecoveryCode(r.code, used: used) : r]));

  Future<void> _use(BuildContext context, Account a, int i) async {
    final s = context.services, l = context.l10n;
    await copyCode(s.settings, a.recovery[i].code);
    if (!context.mounted) return;
    context.toast(l.recoveryCopied);
    await _mark(context, a, i, true);
  }

  @override
  Widget build(BuildContext context) {
    final v = context.services.vault, l = context.l10n, c = context.colors;
    return ListenableBuilder(
      listenable: v,
      builder: (context, _) {
        final a = v.accounts.where((a) => a.id == id).firstOrNull;
        if (a == null) return const Scaffold();
        final list = a.recovery;
        return Scaffold(
          appBar: AppBar(title: Text(l.recovery), actions: [
            if (list.isNotEmpty)
              IconButton(
                  tooltip: l.ctCopyAll,
                  icon: const Icon(Icons.copy_all_outlined),
                  onPressed: list.every((r) => r.used) ? null : () => unawaited(_copyAll(context, a))),
            if (list.isNotEmpty)
              IconButton(
                  tooltip: l.ctPrint,
                  icon: const Icon(Icons.print_outlined),
                  onPressed: list.every((r) => r.used) ? null : () => unawaited(_print(context, a))),
            if (list.isNotEmpty)
              IconButton(
                  tooltip: l.recoveryClear,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (await confirm(context, title: l.recoveryClear, body: l.recoveryClearBody, action: l.deleteForever, danger: true)) {
                      await v.update(a.copyWith(recovery: const []));
                    }
                  }),
            const SizedBox(width: 8),
          ]),
          floatingActionButton: FloatingActionButton.extended(
              onPressed: () => unawaited(_add(context, a)), icon: const Icon(Icons.add), label: Text(l.recoveryAdd)),
          body: PageBody(padding: const EdgeInsets.fromLTRB(16, 8, 16, 110), children: [
            Section(
              title: list.isEmpty ? a.title : '${a.title} · ${l.recoveryLeft(list.where((r) => !r.used).length, list.length)}',
              footer: l.recoveryHelp,
              children: [
                if (list.isEmpty)
                  ListTile(leading: const Icon(Icons.key_off_outlined), title: Text(l.recoveryEmpty))
                else
                  for (final (i, r) in list.indexed) ...[
                    if (i > 0) const Divider(indent: 18, endIndent: 18),
                    ListTile(
                      title: Text(r.code,
                          style: TextStyle(
                              fontFeatures: const [FontFeature.tabularFigures()],
                              letterSpacing: 1,
                              color: r.used ? c.onSurfaceVariant : c.onSurface,
                              decoration: r.used ? TextDecoration.lineThrough : null)),
                      subtitle: Text(r.used ? l.recoveryUsed : l.recoveryUse),
                      trailing: Checkbox(
                          semanticLabel: l.recoveryUsed, value: r.used, onChanged: (x) => unawaited(_mark(context, a, i, x!))),
                      onTap: () => unawaited(_use(context, a, i)),
                    ),
                  ],
              ],
            ),
          ]),
        );
      },
    );
  }
}

/// Dán mã dự phòng, xem ngay ứng dụng tách ra được những mã nào trước khi lưu.
class _AddDialog extends StatefulWidget {
  const _AddDialog();

  @override
  State<_AddDialog> createState() => _AddDialogState();
}

class _AddDialogState extends State<_AddDialog> {
  final _field = TextEditingController();
  bool _lines = false;

  @override
  void initState() {
    super.initState();
    _field.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, codes = RecoveryCode.parse(_field.text, wholeLines: _lines);
    return AlertDialog(
      title: Text(l.recoveryAdd),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
          TextField(
              controller: _field,
              autofocus: true,
              minLines: 4,
              maxLines: 8,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(hintText: l.ctRecoveryPaste, hintMaxLines: 4)),
          if (codes.isNotEmpty) ...[
            Text(l.ctRecoveryFound(codes.length), style: context.texts.titleSmall),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final r in codes.take(24))
                DecoratedBox(
                  decoration: BoxDecoration(color: context.colors.surfaceContainerHigh, borderRadius: BorderRadius.circular(8)),
                  child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), child: Text(r.code, style: context.texts.bodySmall)),
                ),
              if (codes.length > 24) Text('+ ${codes.length - 24}'),
            ]),
          ],
          CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(l.ctRecoveryLines),
              value: _lines,
              onChanged: (x) => setState(() => _lines = x!)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(onPressed: codes.isEmpty ? null : () => Navigator.pop(context, codes), child: Text(l.save)),
      ],
    );
  }
}
