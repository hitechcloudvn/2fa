import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../data/settings.dart';
import '../data/sync.dart';
import '../platform/bridge.dart';
import 'account_card.dart';
import 'account_detail.dart';
import 'account_menu.dart';
import 'add_flow.dart';
import 'art.dart';
import 'browser_page.dart';
import 'check_page.dart';
import 'backup_page.dart';
import 'code_page.dart';
import 'command_palette.dart';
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
import 'tag_style.dart';
import 'tags_page.dart';
import 'trash_page.dart';

/// Phím tắt toàn máy vừa bấm: đưa con trỏ vào ô tìm kiếm.
final searchRequests = ValueNotifier(0);

/// Một chỗ trên danh sách. Tài khoản nhiều nhãn hiện ở nhiều nhóm nên cần khoá riêng cho từng chỗ.
typedef _Slot = (String key, Account account);

/// Một nhóm trong danh sách. [title] null là danh sách không chia nhóm.
typedef _Group = ({String key, String? title, String? tag, List<Account> accounts});

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _query = TextEditingController();
  final _focus = FocusNode(), _page = FocusNode();
  final _tick = ValueNotifier(0);
  late final Timer _timer;

  /// Giữ lại qua lần khoá rồi mở. Không ghi ra tệp, vì tên nhãn cũng là dữ liệu riêng.
  static final _tags = <String>{};

  /// Chọn nhiều nhãn: true là phải có đủ, false là có một nhãn cũng được.
  static bool _everyTag = false;

  /// Chỉ xem vài tài khoản vừa dùng.
  static bool _recent = false;
  static const _recentCount = 10;

  /// Tài khoản ở khung chi tiết. Null là lấy tài khoản đầu danh sách.
  static String? _open;

  /// Các tài khoản đang chọn. Rỗng là không ở chế độ chọn nhiều.
  final _picked = <String>{};

  /// Thứ tự đang hiện trên màn hình, cho phím tắt chép mã.
  List<Account> _shown = const [];

  /// Các hàng đang hiện, để phím mũi tên đi đúng theo cột.
  List<List<_Slot>> _rows = const [];
  final _nodes = <String, FocusNode>{};
  int _second = 0;

  /// Chỉ lượt hiện đầu tiên mới trượt vào, cuộn lại thì hiện ngay.
  bool _entering = true;

  /// Đang kéo tệp qua cửa sổ.
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) => _beat());
    Timer(const Duration(milliseconds: 900), () => _entering = false);
    _query.addListener(() => setState(() {}));
    searchRequests.addListener(_search);
    FocusManager.instance.addListener(_keepFocus);
  }

  void _beat() {
    // Không ai nhìn thì không vẽ lại.
    if (!TickerMode.valuesOf(context).enabled) return;
    if (WidgetsBinding.instance.lifecycleState case AppLifecycleState.hidden || AppLifecycleState.paused || AppLifecycleState.detached) return;
    final s = context.services.settings;
    // Không có gì chuyển động thì mỗi giây một nhịp là đủ, và người chọn giảm chuyển động cũng không thấy vòng chạy.
    if (s.timerStyle == TimerStyle.number || MediaQuery.disableAnimationsOf(context)) {
      final now = clockOf(s)().millisecondsSinceEpoch ~/ 1000;
      if (now == _second) return;
      _second = now;
    }
    _tick.value++;
  }

  /// Đóng trình đơn hoặc trang con xong, tiêu điểm rơi về khung ngoài của trang nên mọi phím tắt im lặng. Kéo nó về.
  void _keepFocus() {
    if (FocusManager.instance.primaryFocus case final FocusScopeNode scope
        when isDesktop && _page.ancestors.contains(scope) && (ModalRoute.of(context)?.isCurrent ?? false)) {
      _page.requestFocus();
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_keepFocus);
    for (final n in _nodes.values) {
      n.dispose();
    }
    _page.dispose();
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

  /// Tới thẻ kế bên theo phím mũi tên. Ở hàng đầu mà bấm lên thì về ô tìm kiếm.
  bool _walk(int dx, int dy) {
    final rows = _rows;
    var r = rows.indexWhere((row) => row.any((s) => _nodes[s.$1]?.hasPrimaryFocus ?? false)), c = 0;
    if (r < 0) {
      if (dy <= 0) return false;
      // Chưa chọn thẻ nào: bắt đầu từ thẻ đầu tiên nhìn thấy được. Thẻ vừa cuộn khuất vẫn còn trong cây nên phải xem vị trí.
      final top = MediaQuery.paddingOf(context).top + 60;
      r = rows.indexWhere((row) => switch (_nodes[row.first.$1]?.context?.findRenderObject()) {
            final RenderBox box when box.attached => box.localToGlobal(Offset.zero).dy >= top,
            _ => false,
          });
      if (r < 0) return false;
    } else {
      c = rows[r].indexWhere((s) => _nodes[s.$1]?.hasPrimaryFocus ?? false) + dx;
      r += dy;
      if (c < 0) c = --r < 0 ? 0 : rows[r].length - 1;
      if (r >= 0 && dx > 0 && c >= rows[r].length) (r, c) = (r + 1, 0);
      if (r < 0) {
        _focus.requestFocus();
        return true;
      }
      if (r >= rows.length) return true;
    }
    final node = _nodes[rows[r][c.clamp(0, rows[r].length - 1)].$1], card = node?.context;
    if (node == null || card == null) return true;
    node.requestFocus();
    unawaited(Scrollable.ensureVisible(card,
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 120),
        alignmentPolicy: dx + dy > 0 ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd : ScrollPositionAlignmentPolicy.keepVisibleAtStart));
    return true;
  }

  Account? get _focused {
    for (final row in _rows) {
      for (final (key, a) in row) {
        if (_nodes[key]?.hasPrimaryFocus ?? false) return a;
      }
    }
    return null;
  }

  /// Mũi tên đi trong danh sách, Enter chép mã. Trên máy tính, gõ thẳng là tìm, không cần bấm vào ô trước.
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final typing = _focus.hasFocus, plain = !HardwareKeyboard.instance.isControlPressed && !HardwareKeyboard.instance.isMetaPressed && !HardwareKeyboard.instance.isAltPressed;
    if (plain && !_query.value.composing.isValid) {
      final step = switch (e.logicalKey) {
        LogicalKeyboardKey.arrowDown => (0, 1),
        LogicalKeyboardKey.arrowUp => (0, -1),
        LogicalKeyboardKey.arrowLeft when !typing && _focused != null => (-1, 0),
        LogicalKeyboardKey.arrowRight when !typing && _focused != null => (1, 0),
        _ => null,
      };
      if (step != null && _walk(step.$1, step.$2)) return KeyEventResult.handled;
      if (e is KeyDownEvent && (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter)) {
        if (_focused case final a?) {
          _picked.isNotEmpty ? _pick(a) : unawaited(copyAccountCode(context, a));
          return KeyEventResult.handled;
        }
      }
    }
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

  /// Ô tìm nhanh. Các trang lấy từ trình đơn, nên trang mới thêm vào đó là có luôn ở đây.
  Future<void> _palette() {
    final s = context.services, l = context.l10n;
    return showPalette(context,
        onSettings: (text) => context.push(SettingsPage(find: text)),
        actions: [
          (Icons.add, l.add, () => showAddSheet(context)),
          ..._Menu.entries(context, (icon, title, go) => (icon, title, go)),
          (Icons.settings_outlined, l.settings, () => context.push(const SettingsPage())),
          (Icons.swap_vert, l.reorder, () => context.push(const ReorderPage())),
          (Icons.visibility_off_outlined, s.settings.privacy ? l.uiPrivacyOff : l.uiPrivacyOn, () => s.settings.privacy = !s.settings.privacy),
          for (final (icon, layout, title) in layoutChoices(l))
            if (layout != s.settings.layout) (icon, '${l.uiLayout}: $title', () => s.settings.layout = layout),
          if (s.vault.hasLock) (Icons.lock_outline, l.lockNow, () => unawaited(s.vault.lock())),
          if (!s.settings.privacy)
            for (final t in s.vault.tags)
              (tagStyles(s.vault)[t].iconData, t, () => setState(() {
                    _recent = false;
                    _tags
                      ..clear()
                      ..add(t);
                  })),
        ]);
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

  /// Tên và phần để tìm, đã bỏ dấu. Nhớ theo từng bản tài khoản: danh sách dựng lại sau mỗi lần chép mã, bỏ dấu lại cả
  /// nghìn tài khoản thì khựng thấy rõ.
  static final _plainCache = Expando<(String, String)>();
  static (String, String) _plain(Account a) =>
      _plainCache[a] ??= (foldText(a.title), foldText('${a.issuer} ${a.name} ${a.note} ${a.tags.join(' ')}'));

  List<Account> _visible(List<Account> all, Settings s) {
    final words = foldText(_query.text).split(' ').where((w) => w.isNotEmpty).toList();
    bool tagged(Account a) => _tags.isEmpty || (_everyTag ? _tags.every(a.tags.contains) : _tags.any(a.tags.contains));
    final list = [
      for (final a in all)
        if (!a.hidden && tagged(a) && (!_recent || a.lastUsed > 0) &&
            words.every(_plain(a).$2.contains))
          a
    ];
    if (_recent) return (list..sort((a, b) => b.lastUsed.compareTo(a.lastUsed))).take(_recentCount).toList();
    // Bỏ dấu một lần cho mỗi tên, không phải ở mỗi phép so.
    final names = s.sort == SortMode.name ? {for (final a in list) a.id: _plain(a).$1} : const <String, String>{};
    int by(Account a, Account b) => switch (s.sort) {
          SortMode.manual => a.order.compareTo(b.order),
          SortMode.name => names[a.id]!.compareTo(names[b.id]!),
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
  List<_Group> _groups(List<Account> list, ListGroup by) {
    // Đang lọc theo một nhãn thì gom theo nhãn không còn ý nghĩa.
    if (by == ListGroup.none || _recent || (by == ListGroup.tag && _tags.length == 1)) return [(key: '', title: null, tag: null, accounts: list)];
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
      if (pinned.isNotEmpty) (key: 'pinned', title: l.pinned, tag: null, accounts: pinned),
      for (final k in groups.keys.toList()..sort())
        (key: '${by.name}:$k', title: names[k]!.isEmpty ? l.unnamed : names[k], tag: by == ListGroup.tag ? names[k] : null, accounts: groups[k]!),
      if (rest.isNotEmpty) (key: 'rest', title: l.listNoTag, tag: null, accounts: rest),
    ];
  }

  /// Nhóm đang gập. Nằm trong kho đã mã hoá vì khoá nhóm chứa tên nhãn.
  Set<String> get _folded => {if (context.services.vault.localValue('foldedGroups') case final List<Object?> x) ...x.whereType<String>()};

  void _fold(String key) {
    final all = _folded;
    if (!all.remove(key)) all.add(key);
    unawaited(context.services.vault.setLocal('foldedGroups', all.isEmpty ? null : all.toList()));
    // Kho chỉ báo thay đổi sau khi ghi xong. Đĩa chậm thì bấm mà chưa thấy gập.
    setState(() {});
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
        key(LogicalKeyboardKey.keyK): () => unawaited(_palette()),
        SingleActivator(LogicalKeyboardKey.keyH, control: !useMeta, meta: useMeta, shift: true): () => s.settings.privacy = !s.settings.privacy,
        key(LogicalKeyboardKey.keyN): () => showAddSheet(context),
        key(LogicalKeyboardKey.keyL): () => unawaited(s.vault.lock()),
        key(LogicalKeyboardKey.comma): () => context.push(const SettingsPage()),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          _query.clear();
          // Trả tiêu điểm về trang, không bỏ hẳn, để gõ tiếp vẫn là tìm.
          _page.requestFocus();
          setState(_picked.clear);
        },
      },
      child: Focus(
        focusNode: _page,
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
                      builder: (context, _) => _content(context, wide, pane: _hasPane(box.maxWidth)),
                    ),
                  )),
                ),
                if (box.maxWidth >= _paneFrom)
                  ListenableBuilder(
                    listenable: Listenable.merge([s.vault, s.settings]),
                    builder: (context, _) => _hasPane(box.maxWidth) ? _pane(box.maxWidth >= 1300 ? 400 : 340) : const SizedBox(),
                  ),
              ]),
            );
          }),
        ),
      ),
    );
  }

  static const _paneFrom = 1100.0;
  bool _hasPane(double width) => width >= _paneFrom && context.services.settings.detailPane && context.services.vault.accounts.isNotEmpty;

  Widget _pane(double width) {
    final s = context.services, c = context.colors;
    final a = s.vault.accounts.where((a) => a.id == _open && !a.hidden).firstOrNull ?? _shown.firstOrNull;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const VerticalDivider(width: 1),
      SizedBox(
        width: width,
        child: Material(
          color: c.surface,
          child: SafeArea(
            left: false,
            child: a == null
                ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(context.l10n.uiPaneEmpty, textAlign: TextAlign.center, style: TextStyle(color: c.onSurfaceVariant))))
                : AccountDetail(key: ValueKey(a.id), a, tick: _tick, now: clockOf(s.settings), pane: true),
          ),
        ),
      ),
    ]);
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

  Widget _content(BuildContext context, bool wide, {required bool pane}) {
    final s = context.services, l = context.l10n;
    final all = s.vault.accounts, tags = s.vault.tags;
    _tags.removeWhere((t) => !tags.contains(t));
    final used = all.any((a) => a.lastUsed > 0 && !a.hidden);
    if (!used) _recent = false;
    final folded = _query.text.isEmpty ? _folded : const <String>{}, styles = tagStyles(s.vault), privacy = s.settings.privacy;
    final list = _visible(all, s.settings), groups = _groups(list, s.settings.listGroup);
    _shown = [for (final g in groups) if (!folded.contains(g.key)) ...g.accounts];
    final now = clockOf(s.settings), layout = s.settings.layout, gap = layout == CardLayout.normal ? 12.0 : layout == CardLayout.grid ? 10.0 : 8.0;
    if (_picked.isNotEmpty) _picked.retainAll({for (final a in all) a.id});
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
                    onPalette: wide && isDesktop ? () => unawaited(_palette()) : null,
                    // Gõ vài chữ rồi Enter là có mã, không cần rời bàn phím.
                    onSubmit: () {
                      if (_query.text.isNotEmpty && _shown.isNotEmpty) unawaited(copyAccountCode(context, _shown.first));
                    },
                  ),
          ),
        ),
      ),
      // Tên nhãn cũng là thứ cần che.
      if ((tags.isNotEmpty || used && all.length > 5) && !privacy)
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(spacing: 8, children: [
              ChoiceChip(
                label: Text(l.all),
                selected: _tags.isEmpty && !_recent,
                showCheckmark: false,
                onSelected: (_) => setState(() {
                  _recent = false;
                  _tags.clear();
                }),
              ),
              if (used && all.length > 5)
                ChoiceChip(
                    avatar: Icon(Icons.history, size: 17, color: context.colors.onSurfaceVariant),
                    label: Text(l.uiRecent),
                    selected: _recent,
                    showCheckmark: false,
                    onSelected: (on) => setState(() => _recent = on)),
              for (final t in tags)
                ChoiceChip(
                  avatar: styles[t] == null ? null : Icon(styles[t].iconData, size: 17, color: styles[t].ink(context) ?? context.colors.onSurfaceVariant),
                  label: Text(t),
                  selected: _tags.contains(t),
                  showCheckmark: false,
                  onSelected: (on) => setState(() => on ? _tags.add(t) : _tags.remove(t)),
                ),
            ]),
          ),
        ),
      if (all.isNotEmpty) const SliverToBoxAdapter(child: ReminderCard()),
      if (_tags.length > 1 && !privacy)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                  onPressed: () => setState(() => _everyTag = !_everyTag),
                  icon: Icon(_everyTag ? Icons.join_inner : Icons.join_full, size: 18),
                  label: Text(_everyTag ? l.uiTagsAll : l.uiTagsAny)),
            ),
          ),
        ),
      if (all.isNotEmpty && !s.backup.enabled && !s.settings.hideBackupHint)
        const SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 10), sliver: SliverToBoxAdapter(child: _BackupHint())),
      if (all.isEmpty)
        // Thu hẹp bằng lề của sliver chứ không bằng ConstrainedBox: chiều cao cần có được tính theo bề rộng ở đây, đo theo
        // cả cửa sổ rộng thì chữ ít dòng hơn thật và phần dưới bị tràn khi cửa sổ thấp.
        SliverLayoutBuilder(
          builder: (context, box) => SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: box.crossAxisExtent > 360 ? (box.crossAxisExtent - 312) / 2 : 24),
              sliver: const SliverFillRemaining(hasScrollBody: false, child: _Empty())),
        )
      else if (list.isEmpty)
        SliverFillRemaining(
            hasScrollBody: false,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 14, children: [
              const Art(ArtKind.search, size: 156),
              Text(l.noMatch, textAlign: TextAlign.center, style: TextStyle(color: context.colors.onSurfaceVariant)),
            ]))
      else ...[
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverLayoutBuilder(builder: (context, box) {
            final width = box.crossAxisExtent, zoom = MediaQuery.textScalerOf(context).scale(100) / 100;
            // Thẻ gọn chỉ một hàng nên cần rộng hơn mới chia cột. Lưới ô thì chữ lớn cần ô lớn.
            final columns = switch (layout) {
              CardLayout.normal => (width / 400).floor().clamp(1, 4),
              CardLayout.compact => (width / 440).floor().clamp(1, 4),
              CardLayout.grid => ((width + gap) / ((width < 500 ? 134 : 190) * (zoom < 1 ? 1 : zoom) + gap)).floor().clamp(1, 8),
            };
            // Một danh sách duy nhất gồm cả tên nhóm lẫn hàng thẻ, để nhiều nhóm vẫn chỉ dựng phần đang thấy.
            final items = <Object>[
              for (final g in groups) ...[
                if (g.title != null) g,
                if (!folded.contains(g.key))
                  for (var i = 0; i < g.accounts.length; i += columns)
                    <_Slot>[for (final a in g.accounts.skip(i).take(columns)) ('${g.key}/${a.id}', a)],
              ],
            ];
            _rows = [for (final x in items) if (x is List<_Slot>) x];
            final order = {for (final (i, r) in _rows.indexed) r.first.$1: i * columns};
            return SliverList.builder(
              itemCount: items.length,
              // Chia hàng thay vì dùng lưới cố định chiều cao, để cỡ chữ lớn không bị cắt.
              itemBuilder: (context, at) => switch (items[at]) {
                final _Group g => _GroupHeader(
                    g.title!,
                    count: g.accounts.length,
                    style: g.tag == null ? null : styles[g.tag],
                    icon: g.tag == null ? null : styles[g.tag].iconData,
                    concealed: privacy,
                    folded: folded.contains(g.key),
                    onTap: () => _fold(g.key)),
                final List<_Slot> row => Padding(
                    padding: EdgeInsets.only(bottom: gap),
                    child: Row(spacing: gap, children: [
                      for (final (i, (key, a)) in row.indexed)
                        Expanded(
                          child: AccountCard(
                            key: ValueKey(key),
                            account: a,
                            tick: _tick,
                            now: now,
                            focusNode: _nodes.putIfAbsent(key, () => FocusNode(debugLabel: 'thẻ')),
                            styles: styles,
                            current: pane && a.id == _open,
                            // Dùng context của trang: context của thẻ mất ngay khi tài khoản bị xoá, kéo theo nút Hoàn tác.
                            onMenu: () => showAccountMenu(this.context, a, onSelect: () => _pick(a)),
                            onPick: () => _pick(a),
                            onTouch: pane && _open != a.id ? () => setState(() => _open = a.id) : null,
                            onView: pane ? null : () => this.context.push(CodePage(id: a.id)),
                            onEdit: () => this.context.push(EditPage(account: a)),
                            onTrash: () => unawaited(trashWithUndo(this.context, [a])),
                            selected: _picked.isEmpty ? null : _picked.contains(a.id),
                            entrance: _entering ? order[row.first.$1]! + i : null,
                          ),
                        ),
                      for (var i = row.length; i < columns; i++) const Expanded(child: SizedBox()),
                    ]),
                  ),
                _ => const SizedBox(),
              },
            );
          }),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    ]);
  }
}

/// Tên nhóm, chạm để gập hoặc mở.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.title, {required this.count, required this.style, required this.icon, required this.concealed, required this.folded, required this.onTap});
  final String title;
  final int count;
  final TagStyle? style;
  final IconData? icon;
  final bool concealed, folded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors, ink = concealed ? c.onSurfaceVariant : style.ink(context) ?? c.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        header: true,
        expanded: !folded,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
            child: Row(children: [
              if (icon != null) ...[Icon(icon, size: 18, color: ink), const SizedBox(width: 8)],
              Expanded(
                child: Row(spacing: 8, children: [
                  Flexible(
                    child: Text(concealed ? '••••••' : title,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: context.texts.titleSmall?.copyWith(color: ink, fontWeight: FontWeight.w600)),
                  ),
                  Text('$count', style: context.texts.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                ]),
              ),
              AnimatedRotation(
                turns: folded ? -.25 : 0,
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
                child: Icon(Icons.expand_more, size: 20, color: c.onSurfaceVariant),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.controller, required this.focus, required this.showMenu, required this.onSubmit, this.onPalette});
  final VoidCallback onSubmit;
  final VoidCallback? onPalette;
  final TextEditingController controller;
  final FocusNode focus;
  final bool showMenu;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors, s = context.services.settings;
    return Material(
      color: c.surfaceContainerLow,
      shape: StadiumBorder(side: BorderSide(color: c.outlineVariant)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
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
          if (onPalette != null)
            IconButton(
                tooltip: '${l.uiPalette} (${useMeta ? '⌘K' : 'Ctrl+K'})', icon: Icon(useMeta ? Icons.keyboard_command_key : Icons.manage_search, size: useMeta ? 20 : 24), onPressed: onPalette),
          IconButton(
              tooltip: s.privacy ? l.uiPrivacyOff : l.uiPrivacyOn,
              isSelected: s.privacy,
              icon: const Icon(Icons.visibility_outlined),
              selectedIcon: Icon(Icons.visibility_off, color: c.primary),
              onPressed: () => s.privacy = !s.privacy),
          // Màn hình hẹp đang gõ tìm thì nhường chỗ cho chữ.
          if (controller.text.isEmpty || MediaQuery.sizeOf(context).width >= 480) const _SyncButton(),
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
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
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

List<(IconData, CardLayout, String)> layoutChoices(AppLocalizations l) => [
      (Icons.view_agenda_outlined, CardLayout.normal, l.uiLayoutCards),
      (Icons.density_small, CardLayout.compact, l.compact),
      (Icons.grid_view_outlined, CardLayout.grid, l.uiLayoutGrid),
    ];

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
        final CardLayout x => s.layout = x,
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
        for (final (_, x, title) in layoutChoices(l)) CheckedPopupMenuItem(value: x, checked: s.layout == x, child: Text(title)),
        const PopupMenuDivider(),
        CheckedPopupMenuItem(value: 'hide', checked: s.hideCodes, child: Text(l.hideCodes)),
      ],
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({this.permanent = false});
  final bool permanent;

  /// Các trang trong trình đơn. Ô tìm nhanh cũng lấy từ đây, xem [_HomePageState._palette].
  static List<T> entries<T>(BuildContext context, T Function(IconData icon, String title, VoidCallback go) item) {
    final l = context.l10n;
    return [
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
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, s = context.services;
    ListTile item(IconData icon, String text, VoidCallback go) => ListTile(
          leading: Icon(icon),
          title: Text(text),
          shape: const StadiumBorder(),
          contentPadding: const EdgeInsets.symmetric(horizontal: 18),
          onTap: () {
            if (!permanent) Navigator.pop(context);
            go();
          },
        );
    final pages = ListView(padding: const EdgeInsets.fromLTRB(12, 16, 12, 8), children: [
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
        ...entries(context, item),
      ]);
    // Danh sách dài hơn màn hình điện thoại: cài đặt và nút khoá luôn nằm trong tầm mắt.
    return SafeArea(
      child: Column(children: [
        Expanded(child: pages),
        const Divider(height: 1, indent: 28, endIndent: 28),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Column(children: [
            item(Icons.settings_outlined, l.settings, () => context.push(const SettingsPage())),
            ListenableBuilder(
              listenable: s.vault,
              builder: (context, _) => s.vault.hasLock ? item(Icons.lock_outline, l.lockNow, () => unawaited(s.vault.lock())) : const SizedBox(),
            ),
          ]),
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
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 96),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Art(ArtKind.empty),
        const SizedBox(height: 16),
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
    );
  }
}
