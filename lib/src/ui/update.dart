import 'dart:async';
import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../platform/bridge.dart';
import 'common.dart';

/// Đã có bản [version]: Windows thì tải rồi cài luôn, nơi khác thì mở thẳng đường dẫn tới tệp cài.
Future<void> offerUpdate(BuildContext context, String version, String page) async {
  final l = context.l10n, device = context.services.device;
  if (Platform.isWindows) {
    if (!await confirm(context, title: l.updateFound(version), body: l.updateInstallBody, action: l.updateInstall) || !context.mounted) return;
    final done = await showDialog<bool>(context: context, barrierDismissible: false, builder: (_) => _Download(version));
    if (done == false && context.mounted) context.toast(l.updateFailed);
    return;
  }
  if (!await confirm(context, title: l.updateFound(version), body: l.updateFoundBody, action: l.updateOpen)) return;
  final file = installers[Platform.operatingSystem];
  await device.openUrl(file == null ? page : installerUrl(version, file));
}

/// Tải bộ cài, đối chiếu mã kiểm tra, chạy nó rồi thoát. Bộ cài mở lại ứng dụng khi xong.
/// Trả về false khi hỏng, null khi người dùng huỷ.
class _Download extends StatefulWidget {
  const _Download(this.version);
  final String version;

  @override
  State<_Download> createState() => _DownloadState();
}

class _DownloadState extends State<_Download> {
  final _client = http.Client();
  double? _progress;

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  @override
  void dispose() {
    _client.close(); // Huỷ giữa chừng thì ngắt luôn lượt tải.
    super.dispose();
  }

  Future<void> _run() async {
    try {
      final file = installers['windows']!, dir = await Directory.systemTemp.createTemp('hitechcloud-2fa-');
      final setup = File(p.join(dir.path, file));
      await downloadInstaller(
        _client,
        widget.version,
        file,
        setup,
        onProgress: (x) {
          if (mounted) setState(() => _progress = x);
        },
      );
      if (!mounted) return;
      await Process.start(setup.path, const ['/S', '/RELAUNCH'], mode: ProcessStartMode.detached);
      await Bridge.quit();
    } on Object {
      if (mounted) Navigator.pop(context, false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.l10n.updateDownloading(widget.version)),
    content: SizedBox(
      width: 360,
      child: LinearProgressIndicator(value: _progress, minHeight: 6, borderRadius: BorderRadius.circular(6)),
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l10n.cancel))],
  );
}
