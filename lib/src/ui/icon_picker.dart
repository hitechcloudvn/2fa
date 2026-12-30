import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../data/vault.dart';
import 'common.dart';
import 'service_icon.dart';

String kindLabel(AppLocalizations l, ServiceKind k) => switch (k) {
      ServiceKind.social => l.ctKindSocial,
      ServiceKind.work => l.ctKindWork,
      ServiceKind.dev => l.ctKindDev,
      ServiceKind.hosting => l.ctKindHosting,
      ServiceKind.security => l.security,
      ServiceKind.money => l.ctKindMoney,
      ServiceKind.crypto => l.ctKindCrypto,
      ServiceKind.shopping => l.ctKindShopping,
      ServiceKind.games => l.ctKindGames,
      ServiceKind.media => l.ctKindMedia,
      ServiceKind.vietnam => l.ctKindVietnam,
    };

/// Biểu tượng vừa chọn gần đây, chỉ ở máy này. Nằm trong kho mã hoá vì nói lên bạn dùng dịch vụ nào.
extension RecentIcons on Vault {
  static const _key = 'iconRecent';
  List<String> get recentIcons => [
        for (final k in localValue(_key) as List? ?? const [])
          if (serviceIcons.containsKey(k)) k as String,
      ];
  Future<void> rememberIcon(String key) =>
      serviceIcons.containsKey(key) ? setLocal(_key, {key, ...recentIcons}.take(8).toList()) : Future.value();
}

/// Hàng nút lọc theo loại dịch vụ, cuộn ngang được trên màn hình hẹp. [value] null là tất cả.
class KindFilter extends StatelessWidget {
  const KindFilter({super.key, required this.kinds, required this.value, required this.onChanged});
  final Iterable<ServiceKind> kinds;
  final ServiceKind? value;
  final ValueChanged<ServiceKind?> onChanged;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(spacing: 8, children: [
          for (final k in [null, ...kinds])
            ChoiceChip(
                label: Text(k == null ? context.l10n.all : kindLabel(context.l10n, k)),
                selected: value == k,
                showCheckmark: false,
                onSelected: (_) => onChanged(k)),
        ]),
      );
}

/// Hộp chọn biểu tượng. Trả về khoá biểu tượng, `image` để chọn ảnh, `auto` để tự đoán, null là huỷ.
class IconPicker extends StatefulWidget {
  const IconPicker(this.issuer, {super.key});
  final String issuer;

  @override
  State<IconPicker> createState() => _IconPickerState();
}

class _IconPickerState extends State<IconPicker> {
  String _filter = '';
  ServiceKind? _kind;

  bool _matches(String key) {
    final mark = serviceIcons[key];
    if (mark == null) return _kind == null && key.contains(_filter);
    if (_kind != null && mark.kind != _kind) return false;
    return key.contains(_filter) || foldText(mark.label).replaceAll(' ', '').contains(_filter);
  }

  void _pick(String key) {
    context.services.vault.rememberIcon(key).ignore();
    Navigator.pop(context, key);
  }

  Widget _grid(List<String> keys) => SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 68, mainAxisSpacing: 8, crossAxisSpacing: 8),
        itemCount: keys.length,
        itemBuilder: (_, i) {
          final label = serviceIcons[keys[i]]?.label ?? (keys[i] == 'letter' ? context.l10n.ctIconLetters : 'HiTechCloud');
          return Tooltip(
            message: label,
            child: Semantics(
              button: true,
              label: label,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _pick(keys[i]),
                child: Center(child: ServiceIcon(issuer: widget.issuer, icon: keys[i], size: 48)),
              ),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, recent = _filter.isEmpty && _kind == null ? context.services.vault.recentIcons : const <String>[];
    final keys = ['hitechcloud', 'letter', ...serviceIcons.keys].where(_matches).toList();
    Widget title(String text) => SliverToBoxAdapter(
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(text, style: context.texts.titleSmall?.copyWith(color: context.colors.primary))));
    return AlertDialog(
      title: Text(l.changeIcon),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      content: SizedBox(
        width: 460,
        height: 460,
        child: Column(children: [
          TextField(
              decoration: InputDecoration(hintText: l.search, prefixIcon: const Icon(Icons.search)),
              onChanged: (s) => setState(() => _filter = foldText(s).replaceAll(' ', ''))),
          const SizedBox(height: 10),
          KindFilter(kinds: ServiceKind.values, value: _kind, onChanged: (k) => setState(() => _kind = k)),
          const SizedBox(height: 10),
          Expanded(
            child: CustomScrollView(slivers: [
              if (recent.isNotEmpty) ...[title(l.ctIconRecent), _grid(recent), title(l.all)],
              if (keys.isEmpty) SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.all(16), child: Text(l.ctIconNone, textAlign: TextAlign.center))),
              _grid(keys),
            ]),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, 'image'), child: Text(l.iconImage)),
        TextButton(onPressed: () => Navigator.pop(context, 'auto'), child: Text(l.iconAuto)),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
      ],
    );
  }
}
