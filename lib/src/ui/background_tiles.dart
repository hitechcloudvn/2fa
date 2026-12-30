import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/bridge.dart';
import 'common.dart';

/// Chạy ở khay hệ thống và khởi động cùng máy. Chỉ đặt vào trang khi [hasTray].
class BackgroundTiles extends StatefulWidget {
  const BackgroundTiles({super.key});

  @override
  State<BackgroundTiles> createState() => _BackgroundTilesState();
}

class _BackgroundTilesState extends State<BackgroundTiles> {
  /// Null là máy này không làm được.
  bool? _autostart;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    try {
      final on = await Bridge.autostart();
      if (mounted) setState(() => _autostart = on);
    } on MissingPluginException {
      // Môi trường kiểm thử không có phần mã gốc.
    }
  }

  Future<void> _setAutostart(bool on) async {
    if (!await Bridge.setAutostart(on) && mounted) context.toast(Platform.isWindows ? context.l10n.autostartFailed : context.l10n.autostartRefused);
    await _read();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.services.settings, l = context.l10n;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Column(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.move_to_inbox_outlined),
            title: Text(l.tray),
            subtitle: Text(Platform.isWindows ? l.trayBodyWindows : Platform.isLinux ? l.trayBodyLinux : l.trayBody),
            value: s.tray,
            onChanged: (on) {
              s.tray = on;
              // Khởi động cùng máy mà không có khay thì mỗi lần mở máy lại bật ra một cửa sổ.
              if (!on && (_autostart ?? false)) unawaited(_setAutostart(false));
            },
          ),
          if (_autostart != null && s.tray)
            SwitchListTile(
              secondary: const Icon(Icons.power_settings_new),
              title: Text(Platform.isWindows ? l.autostart : l.autostartLogin),
              subtitle: Text(l.autostartBody),
              value: _autostart ?? false,
              onChanged: _setAutostart,
            ),
        ],
      ),
    );
  }
}
