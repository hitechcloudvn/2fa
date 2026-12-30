import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../data/activity.dart';
import 'common.dart';
import 'service_icon.dart';

/// Xem lại trước khi thêm. Mục trùng với tài khoản đang có được bỏ chọn sẵn.
class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key, required this.accounts, this.source, this.errors = const []});
  final List<Account> accounts;
  final String? source;
  final List<String> errors;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  late final Set<int> _duplicates, _selected;

  @override
  void initState() {
    super.initState();
    final v = context.services.vault, list = widget.accounts;
    _duplicates = {
      for (var i = 0; i < list.length; i++)
        if (v.isDuplicate(list[i]) || list.take(i).any((x) => x.sameSecretAs(list[i]))) i
    };
    _selected = {for (var i = 0; i < list.length; i++) if (!_duplicates.contains(i)) i};
  }

  Future<void> _add() async {
    final l = context.l10n;
    final items = [for (final i in _selected.toList()..sort()) widget.accounts[i]];
    final v = context.services.vault;
    await v.add(items);
    await v.record(Event.imported, items.length);
    if (!mounted) return;
    context.toast(l.addedCount(items.length));
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, n = widget.accounts.length;
    return Scaffold(
      appBar: AppBar(title: Text(widget.source == null ? l.reviewTitle : l.reviewFrom(widget.source!))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(onPressed: _selected.isEmpty ? null : _add, child: Text(l.addCount(_selected.length))),
        ),
      ),
      body: PageBody(children: [
        if (widget.errors.isNotEmpty)
          Section(title: l.skippedTitle(widget.errors.length), children: [
            for (final e in widget.errors.take(20))
              ListTile(dense: true, leading: Icon(Icons.warning_amber, color: context.colors.error), title: Text(e)),
          ]),
        if (n > 0)
          Section(children: [
            CheckboxListTile(
              title: Text(l.selectAll),
              tristate: true,
              value: _selected.length == n ? true : (_selected.isEmpty ? false : null),
              onChanged: (_) => setState(() =>
                  _selected.length == n ? _selected.clear() : _selected.addAll([for (var i = 0; i < n; i++) i])),
            ),
            const Divider(height: 1),
            for (final (i, a) in widget.accounts.indexed)
              CheckboxListTile(
                secondary: ServiceIcon(issuer: a.title, size: 38),
                title: Text(a.title.isEmpty ? l.unnamed : a.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text([if (a.name.isNotEmpty) a.name, if (_duplicates.contains(i)) l.duplicate].join(' · '),
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                value: _selected.contains(i),
                onChanged: (v) => setState(() => v! ? _selected.add(i) : _selected.remove(i)),
              ),
          ]),
      ]),
    );
  }
}
