import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import 'common.dart';
import 'tag_style.dart';

/// Tách nhãn người dùng gõ: cách nhau bằng dấu phẩy, bỏ trùng.
List<String> parseTags(String text) =>
    {for (final t in text.split(RegExp('[,，、]'))) if (t.trim().isNotEmpty) t.trim()}.toList();

/// Đổi tên, gộp hoặc bỏ nhãn trên mọi tài khoản cùng lúc.
class TagsPage extends StatelessWidget {
  const TagsPage({super.key});

  /// Thay [tag] bằng [to], hoặc bỏ hẳn khi null. Đổi sang tên đã có là gộp hai nhãn.
  Future<void> _replace(BuildContext context, String tag, String? to) async {
    final v = context.services.vault;
    await v.updateAll([
      for (final a in v.accounts)
        if (a.tags.contains(tag)) a.copyWith(tags: {for (final t in a.tags) t == tag ? to : t}.whereType<String>().toList()),
    ]);
    await moveTagStyle(v, tag, to);
  }

  Future<void> _rename(BuildContext context, String tag) async {
    final to = await askText(context, title: context.l10n.renameTag, label: context.l10n.tags, initial: tag);
    if (to != null && to != tag && context.mounted) await _replace(context, tag, to);
  }

  Future<void> _delete(BuildContext context, String tag) async {
    final l = context.l10n;
    if (await confirm(context, title: l.deleteTag(tag), body: l.deleteTagBody, action: l.deleteTagAction, danger: true) && context.mounted) {
      await _replace(context, tag, null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, v = context.services.vault;
    return Scaffold(
      appBar: AppBar(title: Text(l.manageTags)),
      body: ListenableBuilder(
        listenable: v,
        builder: (context, _) {
          final accounts = v.accounts, styles = tagStyles(v);
          int count(String t) => accounts.where((Account a) => a.tags.contains(t)).length;
          return PageBody(children: [
            Section(footer: l.manageTagsHelp, children: [
              if (v.tags.isEmpty) ListTile(leading: const Icon(Icons.label_off_outlined), title: Text(l.noTags)),
              for (final (i, t) in v.tags.indexed) ...[
                if (i > 0) const Divider(indent: 56),
                ListTile(
                  contentPadding: const EdgeInsets.only(left: 8, right: 8),
                  leading: IconButton(
                      tooltip: l.uiTagStyle,
                      icon: Icon(styles[t].iconData, color: styles[t].ink(context)),
                      onPressed: () => unawaited(showTagStyle(context, t))),
                  title: Text(t),
                  subtitle: Text(l.accountCount(count(t))),
                  trailing: IconButton(
                      tooltip: l.deleteTagAction, icon: const Icon(Icons.delete_outline), onPressed: () => unawaited(_delete(context, t))),
                  onTap: () => unawaited(_rename(context, t)),
                ),
              ],
            ]),
          ]);
        },
      ),
    );
  }
}
