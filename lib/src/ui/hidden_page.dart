import 'dart:async';

import 'package:flutter/material.dart';

import 'account_card.dart';
import 'account_menu.dart';
import 'art.dart';
import 'common.dart';

/// Các tài khoản không hiện ở danh sách chính. Mở trang này phải xác nhận lại người dùng.
class HiddenPage extends StatefulWidget {
  const HiddenPage({super.key});

  @override
  State<HiddenPage> createState() => _HiddenPageState();
}

class _HiddenPageState extends State<HiddenPage> {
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
    final s = context.services, l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.hiddenAccounts)),
      body: ListenableBuilder(
        listenable: s.vault,
        builder: (context, _) {
          final list = [for (final a in s.vault.accounts) if (a.hidden) a];
          return PageBody(children: [
            if (list.isEmpty) ...[
              const Padding(padding: EdgeInsets.only(top: 12, bottom: 20), child: Center(child: Art(ArtKind.hidden))),
              Section(children: [ListTile(leading: const Icon(Icons.visibility_off_outlined), title: Text(l.hiddenEmpty), subtitle: Text(l.hiddenHelp))]),
            ] else
              for (final a in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: AccountCard(
                      key: ValueKey(a.id),
                      account: a,
                      tick: _tick,
                      now: clockOf(s.settings),
                      onMenu: () => showAccountMenu(this.context, a),
                      onPick: () => showAccountMenu(this.context, a)),
                ),
          ]);
        },
      ),
    );
  }
}
