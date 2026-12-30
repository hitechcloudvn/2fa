import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../data/activity.dart';
import 'art.dart';
import 'common.dart';
import 'service_icon.dart';

class TrashPage extends StatelessWidget {
  const TrashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final v = context.services.vault, l = context.l10n;
    Future<void> purge(List<Account> items) async {
      if (await confirm(context,
          title: l.deleteForever, body: l.deleteForeverBody(items.length), action: l.deleteForever, danger: true) &&
          context.mounted &&
          await reauthenticate(context)) {
        await v.deleteForever(items);
        await v.record(Event.deleted, items.length);
      }
    }

    return ListenableBuilder(
      listenable: v,
      builder: (context, _) {
        final items = v.trash;
        return Scaffold(
          appBar: AppBar(title: Text(l.trash), actions: [
            if (items.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: TextButton(onPressed: () => unawaited(purge(items)), child: Text(l.emptyTrash))),
          ]),
          body: items.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(spacing: 14, children: [
                      const Art(ArtKind.trash),
                      Text(l.trashEmpty, textAlign: TextAlign.center, style: TextStyle(color: context.colors.onSurfaceVariant)),
                    ]),
                  ),
                )
              : PageBody(children: [
                  Section(footer: l.trashFooter, children: [
                    for (final a in items)
                      ListTile(
                        leading: ServiceIcon(issuer: a.title, icon: a.icon, size: 38),
                        title: Text(a.title),
                        subtitle: Text([
                          if (a.name.isNotEmpty) a.name,
                          l.daysLeft(trashRetention.inDays -
                              DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(a.deletedAt!)).inDays),
                        ].join(' · ')),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                              tooltip: l.restore,
                              icon: const Icon(Icons.restore),
                              onPressed: () => unawaited(v.restoreFromTrash([a]))),
                          IconButton(
                              tooltip: l.deleteForever,
                              icon: Icon(Icons.delete_forever_outlined, color: context.colors.error),
                              onPressed: () => unawaited(purge([a]))),
                        ]),
                      ),
                  ]),
                ]),
        );
      },
    );
  }
}
