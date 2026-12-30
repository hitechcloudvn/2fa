import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../platform/bridge.dart';
import 'common.dart';

/// Các biểu tượng ứng dụng, vẽ bằng tool/ve-bieu-tuong.py. Tên khớp với AppIcon.kt trên Android và
/// `AppIcon-Tên.appiconset` trên iOS. Chuỗi rỗng là biểu tượng gốc.
const appIcons = ['', 'night', 'ocean', 'jade', 'key'];

/// Chọn biểu tượng hiện trên màn hình chính. Chỉ đặt vào trang khi [hasAppIcons].
class AppIconTile extends StatefulWidget {
  const AppIconTile({super.key});

  @override
  State<AppIconTile> createState() => _AppIconTileState();
}

class _AppIconTileState extends State<AppIconTile> {
  String? _now;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  /// Hỏi lại hệ điều hành thay vì nhớ trong tuỳ chọn: cài lại hoặc chép dữ liệu sang máy khác thì hai bên lệch nhau.
  Future<void> _read() async {
    try {
      final now = await Bridge.appIcon();
      if (mounted) setState(() => _now = now);
    } on Exception {
      // Máy không cho đổi thì không ô nào được đánh dấu.
    }
  }

  Future<void> _choose(String name) async {
    if (name == _now) return;
    try {
      await Bridge.setAppIcon(name);
    } on Exception {
      if (mounted) context.toast(context.l10n.appIconFailed);
    }
    await _read();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors;
    return ListTile(
      leading: const Icon(Icons.apps_outlined),
      title: Text(l.appIcon),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final name in appIcons)
              Semantics(
                selected: _now == name,
                button: true,
                label: _label(l, name),
                child: Tooltip(
                  message: _label(l, name),
                  excludeFromSemantics: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => unawaited(_choose(name)),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18), border: Border.all(width: 2, color: _now == name ? c.primary : Colors.transparent)),
                      child: DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: c.outlineVariant)),
                        child: Image.asset('assets/app-icons/${name.isEmpty ? 'white' : name}.png', width: 48, height: 48, excludeFromSemantics: true),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        Text(l.appIconMoves),
      ]),
    );
  }

  static String _label(AppLocalizations l, String name) => switch (name) {
        'night' => l.appIconNight,
        'ocean' => l.appIconOcean,
        'jade' => l.appIconJade,
        'key' => l.appIconKey,
        _ => l.appIconWhite,
      };
}
