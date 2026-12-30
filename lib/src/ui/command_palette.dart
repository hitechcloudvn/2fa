import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'account_card.dart';
import 'common.dart';
import 'service_icon.dart';

/// Một trang hoặc một việc mở được từ ô tìm nhanh.
typedef PaletteAction = (IconData icon, String title, VoidCallback go);

/// Ô tìm nhanh của máy tính: gõ vài chữ rồi Enter là chép mã, mở trang hoặc làm một việc. [onSettings] mở trang cài
/// đặt với chữ đang gõ, để tới được từng tuỳ chọn mà không phải kê chúng ở đây.
Future<void> showPalette(BuildContext context, {required List<PaletteAction> actions, required void Function(String) onSettings}) async {
  final go = await showDialog<VoidCallback>(context: context, builder: (c) => _Palette(context, actions, onSettings));
  go?.call();
}

class _Palette extends StatefulWidget {
  const _Palette(this.home, this.actions, this.onSettings);

  /// Hộp này đóng trước khi làm, nên mọi việc chạy trên context của danh sách.
  final BuildContext home;
  final List<PaletteAction> actions;
  final void Function(String) onSettings;

  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  final _query = TextEditingController();
  int _at = 0;
  final _marked = GlobalKey();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<(Widget, String, String, VoidCallback)> _results() {
    final s = context.services, l = context.l10n, text = _query.text.trim();
    final words = foldText(text).split(' ').where((w) => w.isNotEmpty);
    bool fits(String t) => words.every(foldText(t).contains);
    // Đang che tên thì ô này cũng không được làm lộ.
    final accounts = [
      if (!s.settings.privacy)
        for (final a in s.vault.accounts)
          if (!a.hidden && fits('${a.issuer} ${a.name} ${a.note} ${a.tags.join(' ')}')) a,
    ]..sort((a, b) => b.lastUsed.compareTo(a.lastUsed));
    return [
      for (final Account a in accounts.take(words.isEmpty ? 5 : 20))
        (
          ServiceIcon(issuer: a.title, icon: a.icon, size: 32),
          a.title.isEmpty ? l.unnamed : a.title,
          a.issuer.isEmpty ? '' : a.name,
          () => unawaited(copyAccountCode(widget.home, a)),
        ),
      for (final (icon, title, go) in widget.actions)
        if (fits(title)) (SizedBox(width: 32, child: Icon(icon, size: 22)), title, '', go),
      if (text.isNotEmpty) (const SizedBox(width: 32, child: Icon(Icons.manage_search, size: 22)), l.uiFind, text, () => widget.onSettings(text)),
    ];
  }

  void _move(int by, int count) {
    if (count == 0) return;
    setState(() => _at = (_at + by) % count);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_marked.currentContext case final c?) unawaited(Scrollable.ensureVisible(c, alignment: .5));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors, found = _results();
    return Dialog(
      alignment: const Alignment(0, -.55),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 520),
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1, found.length),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1, found.length),
          },
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: _query,
              autofocus: true,
              textInputAction: TextInputAction.go,
              onChanged: (_) => setState(() => _at = 0),
              // Tính lại theo chữ đang có: gõ nhanh rồi Enter có thể tới trước khung hình kế tiếp.
              onSubmitted: (_) {
                if (_results().elementAtOrNull(_at) case final x?) Navigator.pop(context, x.$4);
              },
              decoration: InputDecoration(
                  hintText: l.uiPaletteHint,
                  prefixIcon: const Icon(Icons.search),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none),
            ),
            const Divider(),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(8),
                child: Column(children: [
                  for (final (i, (icon, title, more, go)) in found.indexed)
                    ListTile(
                      key: i == _at ? _marked : null,
                      dense: true,
                      selected: i == _at,
                      selectedColor: c.onSurface,
                      selectedTileColor: c.primary.withValues(alpha: .12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      leading: ExcludeSemantics(child: icon),
                      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: more.isEmpty ? null : Text(more, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: i == _at ? Icon(Icons.keyboard_return, size: 16, color: c.onSurfaceVariant) : null,
                      onTap: () => Navigator.pop(context, go),
                    ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
