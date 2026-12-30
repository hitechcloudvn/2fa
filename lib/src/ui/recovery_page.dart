import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import 'common.dart';

/// Mã dự phòng dùng một lần của một tài khoản.
class RecoveryPage extends StatelessWidget {
  const RecoveryPage({super.key, required this.id});
  final String id;

  Future<void> _add(BuildContext context, Account a) async {
    final l = context.l10n, v = context.services.vault, field = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.recoveryAdd),
        content: SizedBox(
          width: 380,
          child: TextField(
              controller: field,
              autofocus: true,
              minLines: 5,
              maxLines: 10,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(hintText: l.recoveryPaste, hintMaxLines: 3)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(c, field.text), child: Text(l.save)),
        ],
      ),
    );
    if (text == null) return;
    final pasted = RecoveryCode.parse(text);
    if (pasted.isEmpty) return;
    await v.edit([a], (x) {
      final known = {for (final r in x.recovery) r.code};
      return x.copyWith(recovery: [...x.recovery, for (final r in pasted) if (!known.contains(r.code)) r]);
    });
  }

  Future<void> _mark(BuildContext context, Account a, int i, bool used) => context.services.vault.edit(
      [a], (x) => x.copyWith(recovery: [for (final r in x.recovery) r.code == a.recovery[i].code ? RecoveryCode(r.code, used: used) : r]));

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
                  tooltip: l.recoveryClear,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (await confirm(context, title: l.recoveryClear, body: l.recoveryClearBody, action: l.deleteForever, danger: true)) {
                      await v.edit([a], (x) => x.copyWith(recovery: const []));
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
