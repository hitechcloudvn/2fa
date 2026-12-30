import 'package:flutter/material.dart';

import '../data/vault.dart';
import 'common.dart';
import 'theme.dart';

/// Màu và biểu tượng người dùng chọn cho một nhãn. Null là để như mặc định.
typedef TagStyle = ({int? color, int? icon});

/// Thứ tự là dữ liệu đã lưu: chỉ thêm vào cuối, không đổi chỗ.
const tagIcons = [
  Icons.label_outline, Icons.work_outline, Icons.home_outlined, Icons.person_outline, Icons.group_outlined, //
  Icons.school_outlined, Icons.account_balance_outlined, Icons.shopping_bag_outlined, Icons.sports_esports_outlined,
  Icons.dns_outlined, Icons.cloud_outlined, Icons.code, Icons.mail_outline, Icons.favorite_outline, Icons.star_outline,
  Icons.shield_outlined, Icons.flight_outlined, Icons.key_outlined,
];

const _key = 'tagStyles';

/// Đọc từ phần riêng của máy này trong kho đã mã hoá, vì tên nhãn cũng là dữ liệu riêng.
Map<String, TagStyle> tagStyles(Vault v) => {
      if (v.localValue(_key) case final Map<Object?, Object?> m)
        for (final MapEntry(:key, :value) in m.entries)
          if ((key, value) case (final String tag, [final int? color, final int? icon])) tag: (color: color, icon: icon),
    };

Future<void> setTagStyle(Vault v, String tag, TagStyle? style) {
  final all = tagStyles(v);
  style == null || style == (color: null, icon: null) ? all.remove(tag) : all[tag] = style;
  return v.setLocal(_key, all.isEmpty ? null : {for (final MapEntry(:key, :value) in all.entries) key: [value.color, value.icon]});
}

/// Nhãn đổi tên thì mang theo màu cũ. Gộp vào nhãn đã có kiểu riêng thì giữ kiểu của nhãn đó.
Future<void> moveTagStyle(Vault v, String from, String? to) async {
  final all = tagStyles(v), style = all[from];
  if (style == null) return;
  if (to != null && !all.containsKey(to)) await setTagStyle(v, to, style);
  await setTagStyle(v, from, null);
}

/// Bản mới hơn có thể đã lưu số mà bản này chưa có.
T? _at<T>(List<T> list, int? i) => i == null || i < 0 || i >= list.length ? null : list[i];

extension TagLook on TagStyle? {
  IconData get iconData => _at(tagIcons, this?.icon) ?? tagIcons.first;

  /// Null khi chưa chọn màu.
  Color? ink(BuildContext context) => switch (_at(tagColors, this?.color)) {
        null => null,
        (final light, final dark) => Theme.of(context).brightness == Brightness.dark ? dark : light,
      };
}

/// Chọn màu và biểu tượng, thấy kết quả ngay ở nhãn trên đầu bảng.
Future<void> showTagStyle(BuildContext context, String tag) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (_) {
        final v = context.services.vault, l = context.l10n;
        return SafeArea(
          child: ListenableBuilder(
            listenable: v,
            builder: (context, _) {
              final style = tagStyles(v)[tag], c = context.colors, ink = style.ink(context) ?? c.primary;
              // Lấy kiểu lúc bấm chứ không phải lúc vẽ: kho báo thay đổi sau khi ghi xong đĩa, bấm liền hai lần sẽ mất lần đầu.
              Widget dot(String label, bool on, Color color, Widget? child, TagStyle Function(TagStyle? now) next) => Semantics(
                    button: true,
                    selected: on,
                    label: label,
                    excludeSemantics: true,
                    onTap: () => setTagStyle(v, tag, next(tagStyles(v)[tag])),
                    child: InkResponse(
                      radius: 26,
                      onTap: () => setTagStyle(v, tag, next(tagStyles(v)[tag])),
                      child: Container(
                        width: 44,
                        height: 44,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 2, color: on ? color : Colors.transparent)),
                        child: child ?? DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
                      ),
                    ),
                  );
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.uiTagStyle, style: context.texts.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  TagPill(tag, style),
                  const SizedBox(height: 16),
                  Wrap(spacing: 4, runSpacing: 4, children: [
                    dot(l.iconAuto, style?.color == null, c.outline, Icon(Icons.format_color_reset_outlined, size: 20, color: c.onSurfaceVariant),
                        (now) => (color: null, icon: now?.icon)),
                    for (final (i, (light, dark)) in tagColors.indexed)
                      dot(l.uiTagColorN(i + 1), style?.color == i, Theme.of(context).brightness == Brightness.dark ? dark : light, null,
                          (now) => (color: i, icon: now?.icon)),
                  ]),
                  const Divider(height: 28),
                  Wrap(spacing: 4, runSpacing: 4, children: [
                    for (final (i, icon) in tagIcons.indexed)
                      dot(l.uiTagIconN(i + 1), (style?.icon ?? 0) == i, ink, Icon(icon, size: 21, color: (style?.icon ?? 0) == i ? ink : c.onSurfaceVariant),
                          (now) => (color: now?.color, icon: i == 0 ? null : i)),
                  ]),
                ]),
              );
            },
          ),
        );
      },
    );

/// Một nhãn chỉ để xem.
class TagPill extends StatelessWidget {
  const TagPill(this.tag, this.style, {super.key});
  final String tag;
  final TagStyle? style;

  @override
  Widget build(BuildContext context) {
    final c = context.colors, ink = style.ink(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 5, 12, 5),
      decoration: BoxDecoration(
          color: (ink ?? c.onSurfaceVariant).withValues(alpha: .10),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: ink?.withValues(alpha: .4) ?? c.outlineVariant)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(style.iconData, size: 16, color: ink ?? c.onSurfaceVariant),
        const SizedBox(width: 6),
        Flexible(child: Text(tag, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.texts.bodySmall?.copyWith(color: c.onSurface))),
      ]),
    );
  }
}
