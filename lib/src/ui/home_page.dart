import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/settings.dart';
import '../data/sync.dart';
import '../platform/bridge.dart';
import 'account_card.dart';
import 'account_menu.dart';
import 'add_flow.dart';
import 'browser_page.dart';
import 'check_page.dart';
import 'backup_page.dart';
import 'common.dart';
import 'directory_page.dart';
import 'edit_page.dart';
import 'export_page.dart';
import 'health_page.dart';
import 'key_tools_page.dart';
import 'import_page.dart';
import 'reorder_page.dart';
import 'service_icon.dart';
import 'hidden_page.dart';
import 'devices_page.dart';
import 'password_page.dart';
import 'settings_page.dart';
import 'stats_page.dart';
import 'sync_page.dart';
import 'tags_page.dart';
import 'trash_page.dart';

/// Phím tắt toàn máy vừa bấm: đưa con trỏ vào ô tìm kiếm.
final searchRequests = ValueNotifier(0);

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

  /// Giữ lại qua lần khoá rồi mở. Không ghi ra tệp, vì tên nhãn cũng là dữ liệu riêng.
  static String? _tag;

  /// Các tài khoản đang chọn. Rỗng là không ở chế độ chọn nhiều.
  final _picked = <String>{};

  /// Thứ tự đang hiện trên màn hình, cho phím tắt chép mã.
  List<Account> _shown = const [];

  /// Chỉ lượt hiện đầu tiên mới trượt vào, cuộn lại thì hiện ngay.
  bool _entering = true;

  /// Đang kéo tệp qua cửa sổ.
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      // Không ai nhìn thì không vẽ lại.
      if (TickerMode.valuesOf(context).enabled) _tick.value++;
    });
    Timer(const Duration(milliseconds: 900), () => _entering = false);
    _query.addListener(() => setState(() {}));
    searchRequests.addListener(_search);
  }

  @override
  void dispose() {
    searchRequests.removeListener(_search);
    _timer.cancel();
    _query.dispose();
    _focus.dispose();
    _tick.dispose();
    super.dispose();
  }

  void _search() {
    _query.clear();
    _focus.requestFocus();
  }

  /// Trên máy tính, gõ thẳng là tìm, không cần bấm vào ô trước.
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    final ch = e.character, k = HardwareKeyboard.instance;
    if (!isDesktop || e is! KeyDownEvent || _focus.hasFocus || _picked.isNotEmpty) return KeyEventResult.ignored;
    if (ch == null || ch.trim().isEmpty || ch.codeUnitAt(0) < 32 || ch.codeUnitAt(0) == 127) return KeyEventResult.ignored;
    if (k.isControlPressed || k.isMetaPressed || k.isAltPressed) return KeyEventResult.ignored;
    _focus.requestFocus();
    _query.value = TextEditingValue(text: '${_query.text}$ch', selection: TextSelection.collapsed(offset: _query.text.length + ch.length));
    return KeyEventResult.handled;
  }

  Future<void> _dropped(DropDoneDetails d) async {
    setState(() => _dragging = false);
    // Đang mở trang hoặc hộp thoại khác thì tệp không dành cho danh sách này.
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    for (final f in d.files) {
      try {
        if (await f.length() > 20 << 20) throw const FormatException();
        final bytes = await f.readAsBytes();
        if (mounted) await addFromFile(context, bytes);
      } on Exception {
        // Thư mục, hoặc tệp không đọc được.
        if (mounted) context.toast(context.l10n.dropBad(f.name));
      }
      if (!mounted) return;
    }
  }

  void _pick(Account a) => setState(() => _picked.contains(a.id) ? _picked.remove(a.id) : _picked.add(a.id));

  List<Account> get _chosen => [for (final a in context.services.vault.accounts) if (_picked.contains(a.id)) a];

  Future<void> _tagChosen() async {
    final l = context.l10n, v = context.services.vault, chosen = _chosen;
    final text = await askText(context, title: l.setTags, label: l.tags, body: l.setTagsBody(chosen.length), help: l.tagsHelp);
    if (text == null) return;
    final tags = parseTags(text);
    await v.edit(chosen, (a) => a.copyWith(tags: {...a.tags, ...tags}.toList()));
    if (mounted) setState(_picked.clear);
  }

  Future<void> _pinChosen() async {
    final chosen = _chosen, pin = !chosen.every((a) => a.pinned);
    await context.services.vault.updateAll([for (final a in chosen) a.copyWith(pinned: pin)]);
    if (mounted) setState(_picked.clear);
  }

  Future<void> _hideChosen() async {
    final l = context.l10n, v = context.services.vault, chosen = _chosen;
    await v.updateAll([for (final a in chosen) a.copyWith(hidden: true)]);
    if (!mounted) return;
    context.toast(l.hiddenDone(chosen.map((a) => a.title).join(', ')));
    setState(_picked.clear);
  }

  Future<void> _exportChosen() async {
    if (!await reauthenticate(context) || !mounted) return;
    await context.push<void>(TransferPage(only: {..._picked}));
    if (mounted) setState(_picked.clear);
  }

  Future<void> _sendChosen() async {
    if (await inviteDevice(context, only: _chosen) && mounted) setState(_picked.clear);
  }

  Future<void> _trashChosen() async {
    if (await trashWithUndo(context, _chosen) && mounted) setState(_picked.clear);
  }

  List<Account> _visible(List<Account> all, Settings s) {
    final words = foldText(_query.text).split(' ').where((w) => w.isNotEmpty);
    final list = [
      for (final a in all)
        if (!a.hidden && (_tag == null || a.tags.contains(_tag)) &&
            words.every(foldText('${a.issuer} ${a.name} ${a.note} ${a.tags.join(' ')}').contains))
          a
    ];
    int by(Account a, Account b) => switch (s.sort) {
          SortMode.manual => a.order.compareTo(b.order),
          SortMode.name => foldText(a.title).compareTo(foldText(b.title)),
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

  /// Chia [list] đã sắp xếp thành các nhóm có tên. Tài khoản nhiều nhãn hiện ở từng nhãn.
  List<(String?, List<Account>)> _groups(List<Account> list, ListGroup by) {
    // Đang lọc theo một nhãn thì gom theo nhãn không còn ý nghĩa.
    if (by == ListGroup.none || (by == ListGroup.tag && _tag != null)) return [(null, list)];
    final l = context.l10n, names = <String, String>{}, groups = <String, List<Account>>{};
    for (final a in list) {
      if (a.pinned) continue;
      for (final n in by == ListGroup.service ? [a.title] : a.tags) {
        names.putIfAbsent(foldText(n), () => n);
        (groups[foldText(n)] ??= []).add(a);
      }
    }
    final pinned = [for (final a in list) if (a.pinned) a];
    final rest = [for (final a in list) if (by == ListGroup.tag && !a.pinned && a.tags.isEmpty) a];
    return [
      if (pinned.isNotEmpty) (l.pinned, pinned),
      for (final k in groups.keys.toList()..sort()) (names[k]!.isEmpty ? l.unnamed : names[k], groups[k]!),
      if (rest.isNotEmpty) (l.listNoTag, rest),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = context.services, l = context.l10n;
    SingleActivator key(LogicalKeyboardKey k) => SingleActivator(k, control: !useMeta, meta: useMeta);
    return CallbackShortcuts(
      bindings: {
        for (final (i, k) in const [
          LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2, LogicalKeyboardKey.digit3, //
          LogicalKeyboardKey.digit4, LogicalKeyboardKey.digit5, LogicalKeyboardKey.digit6,
          LogicalKeyboardKey.digit7, LogicalKeyboardKey.digit8, LogicalKeyboardKey.digit9,
        ].indexed)
          key(k): () {
            if (i < _shown.length) unawaited(copyAccountCode(context, _shown[i]));
          },
        key(LogicalKeyboardKey.keyF): _focus.requestFocus,
        key(LogicalKeyboardKey.keyN): () => showAddSheet(context),
        key(LogicalKeyboardKey.keyL): () => unawaited(s.vault.lock()),
        key(LogicalKeyboardKey.comma): () => context.push(const SettingsPage()),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          _query.clear();
          _focus.unfocus();
          setState(_picked.clear);
        },
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: PopScope(
          canPop: _picked.isEmpty,
          onPopInvokedWithResult: (_, _) => setState(_picked.clear),
          child: LayoutBuilder(builder: (context, box) {
            final wide = box.maxWidth >= 900;
            return Scaffold(
              drawer: wide ? null : const Drawer(child: _Menu()),
              floatingActionButton: _picked.isNotEmpty
                  ? null
                  : FloatingActionButton.extended(
                      onPressed: () => showAddSheet(context),
                      icon: const Icon(Icons.add),
                      label: Text(l.add),
                    ),
              body: Row(children: [
                if (wide) ...[
                  SizedBox(width: 288, child: Material(color: context.colors.surfaceContainerLow, child: const _Menu(permanent: true))),
                  const VerticalDivider(width: 1),
                ],
                Expanded(
                  child: _dropZone(SafeArea(
                    child: ListenableBuilder(
                      listenable: Listenable.merge([s.vault, s.settings]),
                      builder: (context, _) => _content(context, wide),
                    ),
                  )),
                ),
              ]),
            );
          }),
        ),
      ),
    );
  }

  Widget _dropZone(Widget child) {
    if (!isDesktop) return child;
    final c = context.colors;
    return DropTarget(
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (d) => unawaited(_dropped(d)),
      child: Stack(children: [
        child,
        if (_dragging)
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                margin: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: c.surface.withValues(alpha: .92),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: c.primary, width: 2)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 14, children: [
                  Icon(Icons.file_download_outlined, size: 56, color: c.primary),
                  Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(context.l10n.dropHere, textAlign: TextAlign.center, style: context.texts.titleMedium)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _content(BuildContext context, bool wide) {
    final s = context.services, l = context.l10n;
    final all = s.vault.accounts, tags = s.vault.tags;
    if (_tag != null && !tags.contains(_tag)) _tag = null;
    final list = _visible(all, s.settings), groups = _groups(list, s.settings.listGroup);
    _shown = [for (final (_, g) in groups) ...g];
    final now = clockOf(s.settings);
    // Thẻ gọn chỉ một hàng nên cần rộng hơn mới chia cột.
    final cardWidth = s.settings.compact ? 440 : 400, gap = s.settings.compact ? 8.0 : 12.0;
    _picked.removeWhere((id) => !all.any((a) => a.id == id));
    return CustomScrollView(slivers: [
      // Luôn ở trên cùng, để thao tác chọn nhiều và ô tìm kiếm không trôi mất khi cuộn.
      PinnedHeaderSliver(
        child: Container(
          color: context.colors.surface,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: _picked.isNotEmpty
                ? _PickBar(
                    count: _picked.length,
                    onClose: () => setState(_picked.clear),
                    onAll: () => setState(() => _picked.addAll([for (final a in list) a.id])),
                    pinned: _chosen.every((a) => a.pinned),
                    onPin: () => unawaited(_pinChosen()),
                    onHide: () => unawaited(_hideChosen()),
                    onTag: () => unawaited(_tagChosen()),
                    onExport: () => unawaited(_exportChosen()),
                    onSend: () => unawaited(_sendChosen()),
                    onTrash: () => unawaited(_trashChosen()),
                  )
                : _SearchBar(
                    controller: _query,
                    focus: _focus,
                    showMenu: !wide,
                    // Gõ vài chữ rồi Enter là có mã, không cần rời bàn phím.
                    onSubmit: () {
                      if (_query.text.isNotEmpty && _shown.isNotEmpty) unawaited(copyAccountCode(context, _shown.first));
                    },
                  ),
          ),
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
      if (all.isNotEmpty) const SliverToBoxAdapter(child: ReminderCard()),
      if (all.isNotEmpty && !s.backup.enabled && !s.settings.hideBackupHint)
        const SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 10), sliver: SliverToBoxAdapter(child: _BackupHint())),
      if (all.isEmpty)
        const SliverFillRemaining(hasScrollBody: false, child: _Empty())
      else if (list.isEmpty)
        SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: Text(l.noMatch, style: TextStyle(color: context.colors.onSurfaceVariant))))
      else ...[
        for (final (title, group) in groups) ...[
          if (title != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 8),
                child: Semantics(
                  header: true,
                  child: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.titleSmall?.copyWith(color: context.colors.primary, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverLayoutBuilder(builder: (context, box) {
              final columns = (box.crossAxisExtent / cardWidth).floor().clamp(1, 4);
              // Chia hàng thay vì dùng lưới cố định chiều cao, để cỡ chữ lớn không bị cắt.
              return SliverList.builder(
                itemCount: (group.length + columns - 1) ~/ columns,
                itemBuilder: (context, row) => Padding(
                  padding: EdgeInsets.only(bottom: gap),
                  child: Row(spacing: gap, children: [
                    for (var i = row * columns; i < (row + 1) * columns; i++)
                      Expanded(
                        child: i >= group.length
                            ? const SizedBox()
                            : AccountCard(
                                key: ValueKey(group[i].id),
                                account: group[i],
                                tick: _tick,
                                now: now,
                                // Dùng context của trang: context của thẻ mất ngay khi tài khoản bị xoá, kéo theo nút Hoàn tác.
                                onMenu: () => showAccountMenu(this.context, group[i], onSelect: () => _pick(group[i])),
                                onPick: () => _pick(group[i]),
                                selected: _picked.isEmpty ? null : _picked.contains(group[i].id),
                                entrance: _entering ? i : null,
                              ),
                      ),
                  ]),
                ),
              );
            }),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    ]);
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.controller, required this.focus, required this.showMenu, required this.onSubmit});
  final VoidCallback onSubmit;
  final TextEditingController controller;
  final FocusNode focus;
  final bool showMenu;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors;
    return Material(
      color: c.surfaceContainerLow,
      shape: StadiumBorder(side: BorderSide(color: c.outlineVariant)),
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
              onEditingComplete: onSubmit,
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

/// Thanh thao tác khi chọn nhiều tài khoản, thay chỗ ô tìm kiếm.
class _PickBar extends StatelessWidget {
  const _PickBar(
      {required this.count, required this.pinned, required this.onClose, required this.onAll, required this.onPin, required this.onHide, required this.onTag, required this.onExport, required this.onSend, required this.onTrash});
  final int count;

  /// Mọi mục đang chọn đều đã ghim: nút ghim đổi thành bỏ ghim.
  final bool pinned;
  final VoidCallback onClose, onAll, onPin, onHide, onTag, onExport, onSend, onTrash;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors;
    return Material(
      color: Color.alphaBlend(c.primary.withValues(alpha: .12), c.surfaceContainerLow),
      shape: StadiumBorder(side: BorderSide(color: c.primary.withValues(alpha: .35))),
      child: SizedBox(
        height: 54,
        child: Row(children: [
          const SizedBox(width: 6),
          IconButton(tooltip: l.close, icon: const Icon(Icons.close), onPressed: onClose),
          Expanded(
              child: Text(l.selectedCount(count),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: context.texts.titleSmall?.copyWith(fontWeight: FontWeight.w600))),
          IconButton(tooltip: l.selectAll, icon: const Icon(Icons.select_all), onPressed: onAll),
          IconButton(tooltip: l.sendToDevice, icon: const Icon(Icons.send_to_mobile_outlined), onPressed: onSend),
          PopupMenuButton<VoidCallback>(
            tooltip: l.more,
            onSelected: (go) => go(),
            itemBuilder: (_) => [
              PopupMenuItem(value: onPin, child: ListTile(leading: const Icon(Icons.push_pin_outlined), title: Text(pinned ? l.unpin : l.pin))),
              PopupMenuItem(value: onHide, child: ListTile(leading: const Icon(Icons.visibility_off_outlined), title: Text(l.hide))),
              PopupMenuItem(value: onTag, child: ListTile(leading: const Icon(Icons.label_outline), title: Text(l.setTags))),
              PopupMenuItem(value: onExport, child: ListTile(leading: const Icon(Icons.qr_code_2), title: Text(l.transferQr))),
            ],
          ),
          IconButton(tooltip: l.moveToTrash, icon: Icon(Icons.delete_outline, color: c.error), onPressed: onTrash),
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
        if (sync.enabled && sync.paused) {
          return IconButton(tooltip: l.synPaused, icon: Icon(Icons.pause_circle_outline, color: context.colors.onSurfaceVariant), onPressed: () => context.push(const SyncPage()));
        }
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
        final ListGroup g => s.listGroup = g,
        'reorder' => context.push(const ReorderPage()),
        'compact' => s.compact = !s.compact,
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
        for (final g in ListGroup.values)
          CheckedPopupMenuItem(
            value: g,
            checked: s.listGroup == g,
            child: Text(switch (g) {
              ListGroup.none => l.listGroupNone,
              ListGroup.tag => l.listGroupTag,
              ListGroup.service => l.listGroupService,
            }),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(value: 'reorder', child: ListTile(leading: const Icon(Icons.swap_vert), title: Text(l.reorder))),
        CheckedPopupMenuItem(value: 'compact', checked: s.compact, child: Text(l.compact)),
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
        item(Icons.devices_outlined, l.devices, () => context.push(const DevicesPage())),
        item(Icons.cloud_outlined, l.syncTitle, () => context.push(const SyncPage())),
        if (isDesktop) item(Icons.extension_outlined, l.browsers, () => context.push(const BrowserPage())),
        item(Icons.travel_explore, l.directory, () => context.push(const DirectoryPage())),
        item(Icons.label_outline, l.manageTags, () => context.push(const TagsPage())),
        item(Icons.verified_user_outlined, l.health, () => context.push(const HealthPage())),
        item(Icons.fact_check_outlined, l.checkCode, () => context.push(const CheckPage())),
        item(Icons.password, l.passwordMaker, () => context.push(const PasswordPage())),
        item(Icons.qr_code_2, l.ctKeyTools, () => context.push(const KeyToolsPage())),
        item(Icons.bar_chart, l.ctStats, () => context.push(const StatsPage())),
        item(Icons.visibility_off_outlined, l.hiddenAccounts, () async {
          if (await reauthenticate(context) && context.mounted) await context.push<void>(const HiddenPage());
        }),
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
      decoration: BoxDecoration(
          color: Color.alphaBlend(c.primary.withValues(alpha: .08), c.surfaceContainerLow),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: c.primary.withValues(alpha: .22))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l.backupHintTitle, style: context.texts.titleSmall?.copyWith(color: c.onSurface, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(l.backupHintBody, style: context.texts.bodySmall?.copyWith(color: c.onSurfaceVariant)),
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
