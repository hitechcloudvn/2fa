import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import 'common.dart';
import 'service_icon.dart';

/// Danh bạ dịch vụ: bật xác thực hai lớp ở đâu, và dịch vụ nào đã có trong ứng dụng.
class DirectoryPage extends StatefulWidget {
  const DirectoryPage({super.key});

  @override
  State<DirectoryPage> createState() => _DirectoryPageState();
}

class _DirectoryPageState extends State<DirectoryPage> {
  final _query = TextEditingController();

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.services, l = context.l10n, query = foldText(_query.text.trim());
    // Tài khoản ẩn không được lộ ra ở đây.
    final have = {for (final a in s.vault.accounts) if (!a.hidden) Service.ofIssuer(a.issuer)?.name};
    final list = [for (final x in services) if (foldText([x.name, ...x.aliases].join(' ')).contains(query)) x];
    return Scaffold(
      appBar: AppBar(title: Text(l.directory)),
      body: PageBody(children: [
        TextField(controller: _query, decoration: InputDecoration(labelText: l.search, prefixIcon: const Icon(Icons.search))),
        const SizedBox(height: 14),
        Section(footer: l.directoryHelp, children: [
          if (list.isEmpty) ListTile(title: Text(l.noMatch)),
          for (final x in list)
            ListTile(
              leading: ServiceIcon(issuer: x.name, size: 38),
              title: Text(x.name),
              subtitle: Text(have.contains(x.name) ? l.directoryHave : Uri.parse(x.setup).host),
              trailing: have.contains(x.name)
                  ? Icon(Icons.check_circle, color: context.colors.primary)
                  : Icon(Icons.open_in_new, size: 18, color: context.colors.onSurfaceVariant),
              onTap: () => unawaited(s.device.openUrl(x.setup)),
            ),
        ]),
      ]),
    );
  }
}
