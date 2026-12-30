import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import 'common.dart';
import 'icon_picker.dart';
import 'service_icon.dart';

/// Danh bạ dịch vụ: bật xác thực hai lớp ở đâu, và dịch vụ nào đã có trong ứng dụng.
class DirectoryPage extends StatefulWidget {
  const DirectoryPage({super.key});

  @override
  State<DirectoryPage> createState() => _DirectoryPageState();
}

class _DirectoryPageState extends State<DirectoryPage> {
  final _query = TextEditingController();
  ServiceKind? _kind;

  /// Null là tất cả, true là đã thêm, false là chưa có.
  bool? _have;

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
    final have = {for (final a in s.vault.accounts) if (!a.hidden) ?Service.ofIssuer(a.issuer)?.name};
    final list = [
      for (final x in services)
        if ((_kind == null || x.kind == _kind) &&
            (_have == null || have.contains(x.name) == _have) &&
            foldText([x.name, ...x.aliases].join(' ')).contains(query))
          x
    ];
    final used = {for (final x in services) x.kind};
    return Scaffold(
      appBar: AppBar(title: Text(l.directory)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            // Hơn hai trăm dòng: chỉ dựng những dòng đang thấy.
            child: CustomScrollView(slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                sliver: SliverList.list(children: [
                  TextField(controller: _query, decoration: InputDecoration(labelText: l.search, prefixIcon: const Icon(Icons.search))),
                  const SizedBox(height: 10),
                  KindFilter(kinds: ServiceKind.values.where(used.contains), value: _kind, onChanged: (k) => setState(() => _kind = k)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    for (final (v, text) in [(false, l.ctDirMissing), (true, l.ctDirAdded(have.length))])
                      FilterChip(label: Text(text), selected: _have == v, onSelected: (on) => setState(() => _have = on ? v : null)),
                  ]),
                  const SizedBox(height: 8),
                  Text(l.directoryHelp, style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
                ]),
              ),
              if (list.isEmpty) SliverToBoxAdapter(child: ListTile(title: Text(l.ctDirNone))),
              SliverPadding(
                padding: const EdgeInsets.only(bottom: 32),
                sliver: SliverList.builder(
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final x = list[i], got = have.contains(x.name);
                    return ListTile(
                      leading: ServiceIcon(issuer: x.name, size: 38),
                      title: Text(x.name),
                      subtitle: Text(got ? l.directoryHave : Uri.parse(x.setup).host, maxLines: 2, overflow: TextOverflow.ellipsis),
                      trailing: got
                          ? Icon(Icons.check_circle, color: context.colors.primary)
                          : Icon(Icons.open_in_new, size: 18, color: context.colors.onSurfaceVariant),
                      onTap: () => unawaited(s.device.openUrl(x.setup)),
                    );
                  },
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
