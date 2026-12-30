import 'package:flutter/material.dart';

import '../data/settings.dart';
import 'common.dart';
import 'service_icon.dart';

class ReorderPage extends StatefulWidget {
  const ReorderPage({super.key});

  @override
  State<ReorderPage> createState() => _ReorderPageState();
}

class _ReorderPageState extends State<ReorderPage> {
  // Tài khoản ẩn phải xác nhận mới xem được, nên không hiện ở đây.
  late final _list = [for (final a in context.services.vault.accounts) if (!a.hidden) a]..sort((a, b) => a.order.compareTo(b.order));

  Future<void> _save() async {
    final s = context.services;
    s.settings.sort = SortMode.manual;
    await s.vault.reorder(_list);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.l10n.reorder), actions: [
          Padding(padding: const EdgeInsets.only(right: 12), child: TextButton(onPressed: _save, child: Text(context.l10n.save))),
        ]),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ReorderableListView.builder(
                itemCount: _list.length,
                onReorderItem: (from, to) => setState(() => _list.insert(to, _list.removeAt(from))),
                itemBuilder: (_, i) => ListTile(
                  key: ValueKey(_list[i].id),
                  leading: ServiceIcon(issuer: _list[i].title, icon: _list[i].icon, size: 38),
                  title: Text(_list[i].title.isEmpty ? context.l10n.unnamed : _list[i].title),
                  subtitle: Text(_list[i].name),
                ),
              ),
            ),
          ),
        ),
      );
}
