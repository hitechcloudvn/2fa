import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../platform/qr_image.dart';
import 'common.dart';

/// Quét bằng camera. Trả về danh sách tài khoản; loạt mã của Google được gom đủ rồi mới trả.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key, this.accept});

  /// Chỉ nhận mã có nội dung này rồi trả về nguyên văn. Null là quét tài khoản như thường.
  final bool Function(String text)? accept;

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  final _parts = <int, List<Account>>{};
  int _batch = 0, _size = 0;
  String? _message, _last;
  bool _done = false;

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  void _found(String text) {
    if (_done || text == _last) return;
    _last = text;
    final l = context.l10n, accept = widget.accept;
    if (accept != null || PairingOffer.looksLike(text)) {
      if (accept == null || accept(text)) {
        _done = true;
        Navigator.pop(context, text);
      } else {
        setState(() => _message = l.wrongQr);
      }
      return;
    }
    try {
      if (!isMigrationUri(text)) return _finish([parseOtpAuth(text)]);
      final b = parseMigration(text);
      if (b.batchId != _batch) {
        _parts.clear();
        _batch = b.batchId;
      }
      _size = b.size;
      _parts[b.index] = b.accounts;
      if (_parts.length >= _size) return _finish(_collected);
      setState(() => _message = l.scanNextPart(_parts.length, _size));
    } on FormatException {
      setState(() => _message = l.notOtpQr);
    }
  }

  List<Account> get _collected => [for (final k in _parts.keys.toList()..sort()) ..._parts[k]!];

  void _finish(List<Account> accounts) {
    _done = true;
    Navigator.pop(context, accounts);
  }

  Future<void> _pickImage() async {
    final s = context.services;
    final bytes = await s.vault.withoutAutoLock(() => s.device.pickFile(image: true));
    if (bytes == null) return;
    final text = await decodeQrImage(bytes);
    if (!mounted) return;
    text == null ? setState(() => _message = context.l10n.noQrInImage) : _found(text);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(l.scanQr, style: const TextStyle(color: Colors.white, fontSize: 18)),
        actions: [
          IconButton(tooltip: l.fromImage, icon: const Icon(Icons.image_outlined), onPressed: _pickImage),
          ValueListenableBuilder(
            valueListenable: _controller,
            builder: (_, state, _) => state.torchState == TorchState.unavailable
                ? const SizedBox()
                : IconButton(
                    tooltip: l.torch,
                    icon: Icon(state.torchState == TorchState.on ? Icons.flash_on : Icons.flash_off),
                    onPressed: () => unawaited(_controller.toggleTorch())),
          ),
        ],
      ),
      body: Stack(fit: StackFit.expand, children: [
        MobileScanner(
          controller: _controller,
          onDetect: (capture) {
            for (final b in capture.barcodes) {
              if (b.rawValue != null) _found(b.rawValue!);
            }
          },
          errorBuilder: (context, e) => Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                  e.errorCode == MobileScannerErrorCode.permissionDenied ? l.cameraDenied : l.cameraFailed,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white)),
            ),
          ),
        ),
        IgnorePointer(
          child: Center(
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 3), borderRadius: BorderRadius.circular(28)),
            ),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 48,
          child: SafeArea(
            child: Column(spacing: 12, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(16)),
                child: Text(_message ?? l.scanHelp,
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
              ),
              if (_parts.isNotEmpty)
                FilledButton(onPressed: () => _finish(_collected), child: Text(l.finishWith(_collected.length))),
            ]),
          ),
        ),
      ]),
    );
  }
}
