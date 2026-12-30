import 'dart:async';

import 'package:flutter/material.dart';

import 'account_detail.dart';
import 'common.dart';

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
    final s = context.services;
    return Scaffold(
      appBar: AppBar(leading: const CloseButton()),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: s.vault,
          builder: (context, _) {
            final a = s.vault.accounts.where((a) => a.id == widget.id).firstOrNull;
            return a == null ? const SizedBox() : Center(child: AccountDetail(a, tick: _tick, now: clockOf(s.settings)));
          },
        ),
      ),
    );
  }
}
