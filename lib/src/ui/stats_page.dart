import 'dart:async';
import 'dart:math';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/quick.dart';
import '../data/usage.dart';
import 'common.dart';
import 'icon_picker.dart';
import 'service_icon.dart';

/// Bạn lấy mã bao nhiêu, của dịch vụ nào. Tính trên máy này, không gửi đi đâu và không đồng bộ.
class StatsPage extends StatelessWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final v = context.services.vault, l = context.l10n, locale = Localizations.localeOf(context).toString();
    final number = NumberFormat.decimalPattern(locale);
    return Scaffold(
      appBar: AppBar(title: Text(l.ctStats)),
      body: ListenableBuilder(
        listenable: v,
        builder: (context, _) {
          // Tài khoản ẩn không được lộ ra ở đây.
          final all = [for (final a in v.accounts) if (!a.hidden) a];
          final used = [for (final a in all) if (a.usageCount > 0) a]..sort((a, b) => b.usageCount.compareTo(a.usageCount));
          final days = v.usageDays(30), month = days.fold(0, (n, d) => n + d.$2);
          final kinds = <ServiceKind, int>{};
          for (final a in all) {
            final kind = serviceIcons[a.icon]?.kind ?? serviceIcons[guessIcon(a.issuer)]?.kind;
            if (kind != null) kinds[kind] = (kinds[kind] ?? 0) + 1;
          }
          final byKind = kinds.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
          return PageBody(children: [
            Section(children: [
              _Figure(l.ctStatsAccounts, number.format(all.length)),
              _Figure(l.ctStatsTotal, number.format(used.fold(0, (n, a) => n + a.usageCount))),
              _Figure(l.ctStatsMonth, number.format(month)),
            ]),
            if (month > 0)
              Section(title: l.ctStatsDays, children: [Padding(padding: const EdgeInsets.fromLTRB(16, 18, 16, 14), child: _DayBars(days, locale))]),
            if (used.isNotEmpty)
              Section(title: l.ctStatsTop, children: [
                for (final a in used.take(10))
                  _Bar(
                    leading: ServiceIcon(issuer: a.title, icon: a.icon, size: 34),
                    label: QuickAccess.label(a),
                    detail: l.ctLastUsed(DateFormat.yMMMd(locale).format(DateTime.fromMillisecondsSinceEpoch(a.lastUsed))),
                    value: number.format(a.usageCount),
                    share: a.usageCount / used.first.usageCount,
                  ),
              ]),
            if (byKind.length > 1)
              Section(title: l.ctStatsKinds, children: [
                for (final e in byKind) _Bar(label: kindLabel(l, e.key), value: number.format(e.value), share: e.value / byKind.first.value),
              ]),
            Text(used.isEmpty ? l.ctStatsEmpty : l.ctStatsHelp, style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
            if (month > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: () => unawaited(v.setLocal(usageKey, null)), child: Text(l.ctStatsClear)),
              ),
          ]);
        },
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(label),
        trailing: Text(value, style: context.texts.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
      );
}

/// Một dòng có thanh ngang tỉ lệ với mục đứng đầu.
class _Bar extends StatelessWidget {
  const _Bar({this.leading, required this.label, this.detail, required this.value, required this.share});
  final Widget? leading;
  final String label, value;
  final String? detail;
  final double share;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: leading,
        title: Row(spacing: 12, children: [
          Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
          Text(value, style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
        ]),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 6),
          ExcludeSemantics(
            child: LinearProgressIndicator(
                value: share, minHeight: 6, borderRadius: BorderRadius.circular(4), backgroundColor: context.colors.surfaceContainerHigh),
          ),
          if (detail != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(detail!)),
        ]),
      );
}

/// Cột theo ngày. Chạm hoặc rê chuột vào cột để đọc đúng ngày và số lượt.
class _DayBars extends StatelessWidget {
  const _DayBars(this.days, this.locale);
  final List<(DateTime, int)> days;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final c = context.colors, top = days.fold(1, (m, d) => max(m, d.$2)), day = DateFormat.MMMd(locale);
    final soft = context.texts.bodySmall?.copyWith(color: c.onSurfaceVariant);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('$top', style: soft),
      const Divider(height: 6),
      SizedBox(
        height: 110,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (d, n) in days)
            Expanded(
              child: Tooltip(
                message: '${day.format(d)}: $n',
                triggerMode: TooltipTriggerMode.tap,
                child: ColoredBox(
                  // Vùng chạm cao hết cột, kể cả ngày ít lượt.
                  color: Colors.transparent,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      height: n == 0 ? 0 : max(3, 110 * n / top),
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(color: c.primary, borderRadius: const BorderRadius.vertical(top: Radius.circular(3))),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
      const Divider(height: 1),
      const SizedBox(height: 6),
      Row(children: [Expanded(child: Text(day.format(days.first.$1), style: soft)), Text(day.format(days.last.$1), style: soft)]),
    ]);
  }
}
