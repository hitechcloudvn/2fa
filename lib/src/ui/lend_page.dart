import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/activity.dart';
import 'account_card.dart';
import 'common.dart';
import 'service_icon.dart';

/// Đưa cho người khác các mã của một khoảng thời gian, không đưa khoá.
class LendPage extends StatefulWidget {
  const LendPage({super.key, required this.account});
  final Account account;

  @override
  State<LendPage> createState() => _LendPageState();
}

class _LendPageState extends State<LendPage> {
  int _minutes = 5;

  /// Null là ngay bây giờ.
  DateTime? _from;

  Future<void> _pick() async {
    final now = DateTime.now(), t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_from ?? now));
    if (t == null) return;
    final today = DateTime(now.year, now.month, now.day, t.hour, t.minute);
    // Giờ đã qua thì hiểu là ngày mai.
    setState(() => _from = today.isBefore(now) ? DateTime(now.year, now.month, now.day + 1, t.hour, t.minute) : today);
  }

  Future<void> _copy() async {
    final s = context.services, l = context.l10n, a = widget.account;
    final list = _codes(), f = DateFormat('HH:mm:ss');
    final day = DateFormat.yMMMd(Localizations.localeOf(context).toString()).format(_shown(list.first.$1));
    final text = [
      [a.issuer, a.name].where((x) => x.isNotEmpty).join(' · '),
      '$day, ${_zone()}',
      for (final (start, end, code) in list) '${f.format(_shown(start))} - ${f.format(_shown(end))}   $code',
    ].join('\n');
    await copyCode(s.settings, text);
    await s.vault.record(Event.lent, a.title);
    if (mounted) context.toast(l.lendCopied);
  }

  /// Người nhận có thể ở múi giờ khác, nên ghi rõ.
  String _zone() {
    final o = DateTime.now().timeZoneOffset, m = o.inMinutes.abs();
    return 'UTC${o.isNegative ? '-' : '+'}${m ~/ 60}${m % 60 == 0 ? '' : ':${'${m % 60}'.padLeft(2, '0')}'}';
  }

  Duration get _offset => Duration(milliseconds: context.services.settings.clockOffset);

  /// Mã tính theo giờ đã chỉnh, còn giờ hiện ra là giờ của đồng hồ đang chạy trên máy.
  DateTime _shown(DateTime t) => t.subtract(_offset);
  List<(DateTime, DateTime, String)> _codes() =>
      lentCodes(widget.account, (_from ?? DateTime.now()).add(_offset), Duration(minutes: _minutes));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, a = widget.account, c = context.colors, list = _codes(), f = DateFormat('HH:mm:ss');
    final soft = context.texts.bodyMedium?.copyWith(color: c.onSurfaceVariant, fontFeatures: const [FontFeature.tabularFigures()]);
    return Scaffold(
      appBar: AppBar(title: Text(l.lend)),
      body: PageBody(children: [
        ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 6),
            leading: ServiceIcon(issuer: a.title, icon: a.icon),
            title: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: a.issuer.isEmpty || a.name.isEmpty ? null : Text(a.name)),
        Padding(padding: const EdgeInsets.fromLTRB(6, 4, 6, 18), child: Text(l.lendBody)),
        Section(title: l.lendFor, children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in const [5, 15, 30, 60])
                  ChoiceChip(label: Text(l.minutes(m)), selected: _minutes == m, showCheckmark: false, onSelected: (_) => setState(() => _minutes = m)),
              ]),
            ),
          ),
        ]),
        Section(title: l.lendFrom, children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                ChoiceChip(label: Text(l.lendNow), selected: _from == null, showCheckmark: false, onSelected: (_) => setState(() => _from = null)),
                ChoiceChip(
                    label: Text(_from == null ? l.lendPick : formatTime(context, _from!)),
                    selected: _from != null,
                    showCheckmark: false,
                    onSelected: (_) => unawaited(_pick())),
              ]),
            ),
          ),
        ]),
        FilledButton.icon(onPressed: () => unawaited(_copy()), icon: const Icon(Icons.copy), label: Text(l.lendCopy)),
        const SizedBox(height: 20),
        Section(
          footer: l.lendUntil(formatTime(context, _shown(list.first.$1)), formatTime(context, _shown(list.last.$2))),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(children: [
                for (final (start, end, code) in list.take(4))
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
                    child: Row(children: [
                      Expanded(child: Text('${f.format(_shown(start))} - ${f.format(_shown(end))}', style: soft)),
                      Text(groupCode(code, context.services.settings.grouping),
                          style: context.texts.titleMedium?.copyWith(fontWeight: FontWeight.w600, color: c.primary)),
                    ]),
                  ),
                if (list.length > 4) Text('+ ${list.length - 4}', style: soft),
              ]),
            ),
          ],
        ),
      ]),
    );
  }
}
