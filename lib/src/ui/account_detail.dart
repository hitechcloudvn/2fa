import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import 'account_card.dart';
import 'account_menu.dart';
import 'common.dart';
import 'edit_page.dart';
import 'recovery_page.dart';
import 'service_icon.dart';
import 'tag_style.dart';

/// Mã phóng to kèm mọi thứ biết về một tài khoản. Dùng cho trang phóng to và khung bên phải trên cửa sổ rộng.
class AccountDetail extends StatefulWidget {
  const AccountDetail(this.account, {super.key, required this.tick, required this.now, this.pane = false});
  final Account account;
  final Listenable tick;
  final DateTime Function() now;

  /// Khung bên cạnh danh sách: chữ nhỏ hơn, có nút thao tác, và vẫn ẩn mã khi tuỳ chọn ẩn đang bật. Trang phóng
  /// to thì luôn hiện, vì người dùng vừa bấm để xem. Cuối khung chừa chỗ cho nút Thêm.
  final bool pane;

  @override
  State<AccountDetail> createState() => _AccountDetailState();
}

class _AccountDetailState extends State<AccountDetail> {
  final _changed = ValueNotifier(0);
  bool _revealed = false, _urgent = false;
  Object? _key;
  String _code = '', _next = '';

  @override
  void initState() {
    super.initState();
    widget.tick.addListener(_beat);
  }

  @override
  void didUpdateWidget(AccountDetail old) {
    super.didUpdateWidget(old);
    if (old.tick == widget.tick) return;
    old.tick.removeListener(_beat);
    widget.tick.addListener(_beat);
  }

  @override
  void dispose() {
    widget.tick.removeListener(_beat);
    _changed.dispose();
    super.dispose();
  }

  void _beat() {
    if (_compute()) _changed.value++;
  }

  bool _compute() {
    final a = widget.account, now = widget.now();
    final urgent = a.isTimeBased && remaining(a, now).inMilliseconds < 5000;
    final key = (a.updatedAt, a.counter, a.isTimeBased ? now.millisecondsSinceEpoch ~/ (a.period * 1000) : 0);
    if (key == _key && urgent == _urgent) return false;
    if (key != _key) {
      _code = generateCode(a, now);
      _next = a.isTimeBased ? generateCode(a, now.add(Duration(seconds: a.period))) : '';
    }
    _key = key;
    _urgent = urgent;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    _compute();
    final a = widget.account, s = context.services, l = context.l10n, c = context.colors, pane = widget.pane;
    final masked = pane && !_revealed && (s.settings.hideCodes || s.settings.privacy);
    final concealed = masked && s.settings.privacy;
    final small = context.texts.bodySmall?.copyWith(color: c.onSurfaceVariant), styles = tagStyles(s.vault);
    final left = a.recovery.where((r) => !r.used).length;
    void copy({bool next = false}) => unawaited(copyAccountCode(context, a, next: next));
    Widget fact(IconData icon, String text, [VoidCallback? go]) => ListTile(
        dense: true, leading: Icon(icon, size: 20), title: Text(text, style: context.texts.bodyMedium), trailing: go == null ? null : const Icon(Icons.chevron_right, size: 18), onTap: go);
    return SingleChildScrollView(
      padding: pane ? const EdgeInsets.fromLTRB(20, 28, 20, 96) : const EdgeInsets.fromLTRB(24, 0, 24, 48),
      child: Column(children: [
        concealed
            ? Icon(Icons.shield_outlined, size: 60, color: c.onSurfaceVariant)
            : ServiceIcon(issuer: a.title, icon: a.icon, size: pane ? 60 : 76),
        SizedBox(height: pane ? 14 : 18),
        Text(concealed ? '••••••••' : a.title.isEmpty ? l.unnamed : a.title,
            textAlign: TextAlign.center, style: context.texts.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
        if (a.issuer.isNotEmpty && a.name.isNotEmpty)
          Text(concealed ? '•••••••••••' : a.name, textAlign: TextAlign.center, style: TextStyle(color: c.onSurfaceVariant)),
        SizedBox(height: pane ? 20 : 34),
        InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => masked ? setState(() => _revealed = true) : copy(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: ListenableBuilder(
                listenable: _changed,
                builder: (context, _) => CodeText(masked ? '•' * _code.length : _code,
                    size: pane ? 48 : 92, color: _urgent ? c.error : c.primary, label: masked ? l.codeHidden : null),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(masked ? l.codeHidden : l.tapToCopy, textAlign: TextAlign.center, style: small),
        SizedBox(height: pane ? 20 : 34),
        if (a.isTimeBased) ...[
          CodeCountdown(a, widget.tick, widget.now, size: pane ? 56 : 72),
          const SizedBox(height: 14),
          if (!masked)
            TextButton.icon(
              onPressed: () => copy(next: true),
              icon: const Icon(Icons.copy_outlined, size: 18),
              label: ListenableBuilder(
                  listenable: _changed, builder: (context, _) => Text(l.nextCode(groupCode(_next, s.settings.grouping)))),
            ),
        ] else
          OutlinedButton.icon(
              onPressed: () => unawaited(s.vault.edit([a], (x) => x.copyWith(counter: x.counter + 1))), icon: const Icon(Icons.refresh), label: Text(l.newCode)),
        if (pane && !concealed) ...[
          const SizedBox(height: 18),
          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
            IconButton.outlined(
                tooltip: a.pinned ? l.unpin : l.pin,
                icon: Icon(a.pinned ? Icons.push_pin : Icons.push_pin_outlined),
                onPressed: () => unawaited(s.vault.edit([a], (x) => x.copyWith(pinned: !a.pinned)))),
            IconButton.outlined(tooltip: l.edit, icon: const Icon(Icons.edit_outlined), onPressed: () => context.push(EditPage(account: a))),
            IconButton.outlined(tooltip: l.more, icon: const Icon(Icons.more_horiz), onPressed: () => showAccountMenu(context, a)),
          ]),
        ],
        if (!concealed)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(children: [
              if (a.tags.isNotEmpty) ...[
                const SizedBox(height: 22),
                Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [for (final t in a.tags) TagPill(t, styles[t])]),
              ],
              const SizedBox(height: 22),
              Section(children: [
                if (a.note.isNotEmpty)
                  Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                      child: Align(alignment: Alignment.centerLeft, child: SelectableText(a.note, style: context.texts.bodyMedium))),
                fact(Icons.vpn_key_outlined, a.recovery.isEmpty ? l.recoveryEmpty : '${l.recovery} · ${l.recoveryLeft(left, a.recovery.length)}', () async {
                  if (await reauthenticate(context) && context.mounted) await context.push<void>(RecoveryPage(id: a.id));
                }),
                fact(Icons.history, a.lastUsed == 0 ? l.uiNeverUsed : l.browserLast(formatTime(context, DateTime.fromMillisecondsSinceEpoch(a.lastUsed)))),
                if (a.usageCount > 0) fact(Icons.numbers, l.uiUsedTimes(a.usageCount)),
              ]),
            ]),
          ),
      ]),
    );
  }
}
