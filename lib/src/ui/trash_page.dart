import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../data/activity.dart';
import 'art.dart';
import 'common.dart';
import 'service_icon.dart';

class TrashPage extends StatefulWidget {
  const TrashPage({super.key});

  @override
  State<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends State<TrashPage> {
  final _picked = <String>{};

  Future<void> _purge(List<Account> items) async {
    final v = context.services.vault, l = context.l10n;
    if (!await confirm(context, title: l.deleteForever, body: l.deleteForeverBody(items.length), action: l.deleteForever, danger: true) ||
        !mounted ||
        !await reauthenticate(context)) {
      return;
    }
    await v.deleteForever(items);
    await v.record(Event.deleted, items.length);
    if (mounted) setState(_picked.clear);
  }

  Future<void> _restore(List<Account> items) async {
    final l = context.l10n;
    await context.services.vault.restoreFromTrash(items);
    if (!mounted) return;
    setState(_picked.clear);
    context.toast(l.ctRestored(items.length));
  }

  @override
  Widget build(BuildContext context) {
    final v = context.services.vault, l = context.l10n, c = context.colors;
    return ListenableBuilder(
      listenable: v,
      builder: (context, _) {
        final items = v.trash, chosen = [for (final a in items) if (_picked.contains(a.id)) a], picking = chosen.isNotEmpty;
        return PopScope(
          canPop: !picking,
          onPopInvokedWithResult: (done, _) {
            if (!done) setState(_picked.clear);
          },
          child: Scaffold(
            appBar: AppBar(
              leading: picking ? IconButton(tooltip: l.cancel, icon: const Icon(Icons.close), onPressed: () => setState(_picked.clear)) : null,
              title: Text(picking ? l.selectedCount(chosen.length) : l.trash),
              actions: [
                if (picking) ...[
                  IconButton(tooltip: l.selectAll, icon: const Icon(Icons.select_all), onPressed: () => setState(() => _picked.addAll([for (final a in items) a.id]))),
                  IconButton(tooltip: l.restore, icon: const Icon(Icons.restore), onPressed: () => unawaited(_restore(chosen))),
                  IconButton(
                      tooltip: l.deleteForever, icon: Icon(Icons.delete_forever_outlined, color: c.error), onPressed: () => unawaited(_purge(chosen))),
                ] else if (items.isNotEmpty)
                  Padding(padding: const EdgeInsets.only(right: 12), child: TextButton(onPressed: () => unawaited(_purge(items)), child: Text(l.emptyTrash))),
              ],
            ),
            body: items.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(spacing: 14, children: [
                        const Art(ArtKind.trash),
                        Text(l.trashEmpty, textAlign: TextAlign.center, style: TextStyle(color: c.onSurfaceVariant)),
                      ]),
                    ),
                  )
                : PageBody(children: [
                    Section(footer: l.trashFooter, children: [
                      for (final a in items) _row(context, a, picking),
                    ]),
                  ]),
          ),
        );
      },
    );
  }

  Widget _row(BuildContext context, Account a, bool picking) {
    final l = context.l10n, c = context.colors, on = _picked.contains(a.id);
    final left = trashRetention.inDays - DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(a.deletedAt!)).inDays;
    void toggle() => setState(() => on ? _picked.remove(a.id) : _picked.add(a.id));
    return ListTile(
      selected: on,
      // Chạm vào biểu tượng là chọn, không phải biết trước cách nhấn giữ.
      leading: Tooltip(
        message: l.select,
        child: InkWell(
          onTap: toggle,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox.square(
              dimension: 42, child: Center(child: on ? Icon(Icons.check_circle, color: c.primary, size: 30) : ServiceIcon(issuer: a.title, icon: a.icon, size: 38))),
        ),
      ),
      title: Text(a.title.isEmpty ? l.unnamed : a.title),
      subtitle: Text.rich(TextSpan(children: [
        if (a.name.isNotEmpty) TextSpan(text: '${a.name} · '),
        TextSpan(text: l.daysLeft(left < 0 ? 0 : left), style: left <= 3 ? TextStyle(color: c.error, fontWeight: FontWeight.w600) : null),
      ])),
      onTap: picking ? toggle : null,
      onLongPress: toggle,
      trailing: picking
          ? null
          : Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(tooltip: l.restore, icon: const Icon(Icons.restore), onPressed: () => unawaited(_restore([a]))),
              IconButton(
                  tooltip: l.deleteForever, icon: Icon(Icons.delete_forever_outlined, color: c.error), onPressed: () => unawaited(_purge([a]))),
            ]),
    );
  }
}
