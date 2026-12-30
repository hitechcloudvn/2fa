import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import 'account_card.dart';
import 'common.dart';
import 'service_icon.dart';

/// Một mã phóng to hết màn hình, để đọc từ xa hoặc đọc cho người khác gõ.
class CodePage extends StatefulWidget {
  const CodePage({super.key, required this.id});
  final String id;

  @override
  State<CodePage> createState() => _CodePageState();
}

class _CodePageState extends State<CodePage> {
  final _tick = ValueNotifier(0);
  late final _timer = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick.value++);

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.services, l = context.l10n, c = context.colors, now = clockOf(s.settings);
    return Scaffold(
      appBar: AppBar(leading: const CloseButton()),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: s.vault,
          builder: (context, _) {
            final a = s.vault.accounts.where((a) => a.id == widget.id).firstOrNull;
            if (a == null) return const SizedBox();
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 48),
                child: Column(children: [
                  ServiceIcon(issuer: a.title, icon: a.icon, size: 76),
                  const SizedBox(height: 18),
                  Text(a.title, textAlign: TextAlign.center, style: context.texts.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
                  if (a.issuer.isNotEmpty && a.name.isNotEmpty)
                    Text(a.name, textAlign: TextAlign.center, style: TextStyle(color: c.onSurfaceVariant)),
                  const SizedBox(height: 34),
                  InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => unawaited(copyAccountCode(context, a)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),
                        child: ListenableBuilder(
                          listenable: _tick,
                          builder: (context, _) {
                            final t = now();
                            final urgent = a.isTimeBased && remaining(a, t).inMilliseconds < 5000;
                            return CodeText(generateCode(a, t), size: 92, color: urgent ? c.error : c.primary);
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(l.tapToCopy, style: context.texts.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                  const SizedBox(height: 34),
                  if (a.isTimeBased) ...[
                    CodeCountdown(a, _tick, now, size: 72),
                    const SizedBox(height: 18),
                    ListenableBuilder(
                      listenable: _tick,
                      builder: (context, _) => Text(
                          l.nextCode(groupCode(generateCode(a, now().add(Duration(seconds: a.period))), s.settings.grouping)),
                          style: context.texts.titleMedium?.copyWith(color: c.onSurfaceVariant, fontWeight: FontWeight.w500)),
                    ),
                  ] else
                    OutlinedButton.icon(
                        onPressed: () => unawaited(s.vault.edit([a], (x) => x.copyWith(counter: x.counter + 1))),
                        icon: const Icon(Icons.refresh),
                        label: Text(l.newCode)),
                ]),
              ),
            );
          },
        ),
      ),
    );
  }
}
