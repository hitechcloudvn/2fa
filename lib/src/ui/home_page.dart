import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/settings.dart';
import '../data/sync.dart';
import '../platform/bridge.dart';
import 'account_card.dart';
import 'account_menu.dart';
import 'add_flow.dart';
import 'common.dart';
import 'edit_page.dart';
import 'export_page.dart';
import 'import_page.dart';
import 'reorder_page.dart';
import 'service_icon.dart';
import 'settings_page.dart';
import 'sync_page.dart';
import 'trash_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  final _tick = ValueNotifier(0);
  late final Timer _timer;
  String? _tag;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) => _tick.value++);
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    _query.dispose();
    _focus.dispose();
    _tick.dispose();
    super.dispose();
  }

  List<Account> _visible(List<Account> all, Settings s) {
    final words = _query.text.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    final list = [
      for (final a in all)
        if ((_tag == null || a.tags.contains(_tag)) &&
            words.every('${a.issuer} ${a.name} ${a.note} ${a.tags.join(' ')}'.toLowerCase().contains))
          a
    ];
    int by(Account a, Account b) => switch (s.sort) {
          SortMode.manual => a.order.compareTo(b.order),
          SortMode.name => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
          SortMode.recent => b.lastUsed.compareTo(a.lastUsed),
          SortMode.mostUsed => b.usageCount.compareTo(a.usageCount),
        };
    return list
      ..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        final r = by(a, b);
        return r != 0 ? r : a.order.compareTo(b.order);
      });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.services, l = context.l10n;
    SingleActivator key(LogicalKeyboardKey k) => SingleActivator(k, control: !useMeta, meta: useMeta);
    return CallbackShortcuts(
      bindings: {
        key(LogicalKeyboardKey.keyF): _focus.requestFocus,
        key(LogicalKeyboardKey.keyN): () => showAddSheet(context),
        key(LogicalKeyboardKey.keyL): () => unawaited(s.vault.lock()),
        key(LogicalKeyboardKey.comma): () => context.push(const SettingsPage()),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          _query.clear();
          _focus.unfocus();
        },
      },
      child: Focus(
        autofocus: true,
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 900;
          return Scaffold(
          drawer: wide ? null : const Drawer(child: _Menu()),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => showAddSheet(context),
            icon: const Icon(Icons.add),
            label: Text(l.add),
          ),
          body: Row(children: [
            if (wide) const SizedBox(width: 288, child: Material(child: _Menu(permanent: true))),
            Expanded(
              child: SafeArea(
                child: ListenableBuilder(
                  listenable: Listenable.merge([s.vault, s.settings]),
                  builder: (context, _) => _content(context, wide),
                ),
              ),
            ),
          ]),
        );
        }),
      ),
    );
  }

  Widget _content(BuildContext context, bool wide) {
    final s = context.services, l = context.l10n;
    final all = s.vault.accounts, tags = s.vault.tags;
    if (_tag != null && !tags.contains(_tag)) _tag = null;
    final list = _visible(all, s.settings);
    final now = clockOf(s.settings);
    return CustomScrollView(slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        sliver: SliverToBoxAdapter(
          child: _SearchBar(controller: _query, focus: _focus, showMenu: !wide),
        ),
      ),
      if (tags.isNotEmpty)
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(spacing: 8, children: [
              for (final t in [null, ...tags])
                ChoiceChip(
                  label: Text(t ?? l.all),
                  selected: _tag == t,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _tag = t),
                ),
            ]),
          ),
        ),
      if (all.isNotEmpty && !s.backup.enabled && !s.settings.hideBackupHint)
        const SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 10), sliver: SliverToBoxAdapter(child: _BackupHint())),
      if (all.isEmpty)
        const SliverFillRemaining(hasScrollBody: false, child: _Empty())
      else if (list.isEmpty)
        SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: Text(l.noMatch, style: TextStyle(color: context.colors.onSurfaceVariant))))
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          sliver: SliverLayoutBuilder(builder: (context, box) {
            final columns = (box.crossAxisExtent / 400).floor().clamp(1, 4);
            // Chia hàng thay vì dùng lưới cố định chiều cao, để cỡ chữ lớn không bị cắt.
            return SliverList.builder(
              itemCount: (list.length + columns - 1) ~/ columns,
              itemBuilder: (context, row) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(spacing: 10, children: [
                  for (var i = row * columns; i < (row + 1) * columns; i++)
                    Expanded(
                      child: i >= list.length
                          ? const SizedBox()
                          : AccountCard(
                              key: ValueKey(list[i].id),
                              account: list[i],
                              tick: _tick,
                              now: now,
                              // Dùng context của trang: context của thẻ mất ngay khi tài khoản bị xoá, kéo theo nút Hoàn tác.
                              onMenu: () => showAccountMenu(this.context, list[i]),
                            ),
                    ),
                ]),
              ),
            );
          }),
        ),
    ]);
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.controller, required this.focus, required this.showMenu});
  final TextEditingController controller;
  final FocusNode focus;
  final bool showMenu;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors;
    return Material(
      color: c.surfaceContainer,
      borderRadius: BorderRadius.circular(28),
      child: SizedBox(
        height: 54,
        child: Row(children: [
          const SizedBox(width: 6),
          if (showMenu)
            IconButton(tooltip: l.menu, icon: const Icon(Icons.menu), onPressed: () => Scaffold.of(context).openDrawer())
          else
            const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.search)),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focus,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                  hintText: l.search,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8)),
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(tooltip: l.clear, icon: const Icon(Icons.close), onPressed: controller.clear),
          const _SyncButton(),
          const _SortButton(),
          const SizedBox(width: 6),
        ]),
      ),
    );
  }
}

class _SyncButton extends StatelessWidget {
  const _SyncButton();

  @override
  Widget build(BuildContext context) {
    final sync = context.services.sync, l = context.l10n;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        if (!sync.enabled) {
          return IconButton(
              tooltip: l.syncOff,
              icon: Icon(Icons.cloud_off_outlined, color: context.colors.onSurfaceVariant),
              onPressed: () => context.push(const SyncPage()));
        }
        return IconButton(
          tooltip: switch (sync.state) { SyncState.running => l.syncing, SyncState.failed => l.syncFailed, _ => l.synced },
          icon: switch (sync.state) {
            SyncState.running => const Icon(Icons.cloud_sync_outlined),
            SyncState.failed => Icon(Icons.sync_problem, color: context.colors.error),
            SyncState.idle => Icon(Icons.cloud_done_outlined, color: context.colors.primary),
          },
          onPressed: () => sync.state == SyncState.failed ? context.push(const SyncPage()) : unawaited(sync.run()),
        );
      },
    );
  }
}

class _SortButton extends StatelessWidget {
  const _SortButton();

  @override
  Widget build(BuildContext context) {
    final s = context.services.settings, l = context.l10n;
    return PopupMenuButton<Object>(
      tooltip: l.sort,
      icon: const Icon(Icons.sort),
      onSelected: (v) => switch (v) {
        final SortMode m => s.sort = m,
        'reorder' => context.push(const ReorderPage()),
        _ => s.hideCodes = !s.hideCodes,
      },
      itemBuilder: (_) => [
        for (final m in SortMode.values)
          CheckedPopupMenuItem(
            value: m,
            checked: s.sort == m,
            child: Text(switch (m) {
              SortMode.manual => l.sortManual,
              SortMode.name => l.sortName,
              SortMode.recent => l.sortRecent,
              SortMode.mostUsed => l.sortMostUsed,
            }),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(value: 'reorder', child: ListTile(leading: const Icon(Icons.swap_vert), title: Text(l.reorder))),
        CheckedPopupMenuItem(value: 'hide', checked: s.hideCodes, child: Text(l.hideCodes)),
      ],
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({this.permanent = false});
  final bool permanent;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, s = context.services;
    Widget item(IconData icon, String text, VoidCallback go) => ListTile(
          leading: Icon(icon),
          title: Text(text),
          shape: const StadiumBorder(),
          contentPadding: const EdgeInsets.symmetric(horizontal: 18),
          onTap: () {
            if (!permanent) Navigator.pop(context);
            go();
          },
        );
    return SafeArea(
      child: ListView(padding: const EdgeInsets.fromLTRB(12, 16, 12, 16), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 18),
          child: Row(children: [
            const ServiceIcon(issuer: 'HiTechCloud', size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('HiTechCloud 2FA', style: context.texts.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text(l.tagline, style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
              ]),
            ),
          ]),
        ),
        item(Icons.file_download_outlined, l.importTitle, () => context.push(const ImportPage())),
        item(Icons.file_upload_outlined, l.exportTitle, () => context.push(const ExportPage())),
        item(Icons.cloud_outlined, l.syncTitle, () => context.push(const SyncPage())),
        item(Icons.delete_outline, l.trash, () => context.push(const TrashPage())),
        const Divider(height: 24, indent: 16, endIndent: 16),
        item(Icons.settings_outlined, l.settings, () => context.push(const SettingsPage())),
        ListenableBuilder(
          listenable: s.vault,
          builder: (context, _) => s.vault.hasLock ? item(Icons.lock_outline, l.lockNow, () => unawaited(s.vault.lock())) : const SizedBox(),
        ),
      ]),
    );
  }
}

class _BackupHint extends StatelessWidget {
  const _BackupHint();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
      decoration: BoxDecoration(color: c.primaryContainer, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l.backupHintTitle, style: context.texts.titleSmall?.copyWith(color: c.onPrimaryContainer, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(l.backupHintBody, style: context.texts.bodySmall?.copyWith(color: c.onPrimaryContainer)),
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(children: [
            TextButton(onPressed: () => context.services.settings.hideBackupHint = true, child: Text(l.later)),
            TextButton(onPressed: () => context.push(const SyncPage()), child: Text(l.setUp)),
          ]),
        ),
      ]),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Image.asset('assets/mark.png', height: 96),
            const SizedBox(height: 20),
            Text(l.emptyTitle, textAlign: TextAlign.center, style: context.texts.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(l.emptyBody, textAlign: TextAlign.center, style: TextStyle(color: context.colors.onSurfaceVariant)),
            const SizedBox(height: 24),
            if (canScanCamera)
              FilledButton.icon(
                  onPressed: () => scanAndAdd(context), icon: const Icon(Icons.qr_code_scanner), label: Text(l.scanQr))
            else
              FilledButton.icon(
                  onPressed: () => context.push(const EditPage()), icon: const Icon(Icons.keyboard_outlined), label: Text(l.enterKey)),
            const SizedBox(height: 10),
            OutlinedButton.icon(
                onPressed: () => context.push(const ImportPage()),
                icon: const Icon(Icons.file_download_outlined),
                label: Text(l.importFromOther)),
          ]),
        ),
      ),
    );
  }
}
