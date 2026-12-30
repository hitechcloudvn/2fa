import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';

import '../data/settings.dart';
import '../data/vault.dart';
import '../platform/bridge.dart';
import 'common.dart';
import 'service_icon.dart';
import 'swipe_row.dart';
import 'tag_style.dart';

/// Thẻ một tài khoản: biểu tượng, tên, mã và vòng đếm ngược.
class AccountCard extends StatefulWidget {
  const AccountCard({
    super.key,
    required this.account,
    required this.tick,
    required this.now,
    required this.onMenu,
    required this.onPick,
    this.selected,
    this.entrance,
    this.onTouch,
    this.onView,
    this.onEdit,
    this.onTrash,
    this.focusNode,
    this.current = false,
    this.styles = const {},
  });
  final Account account;

  /// Báo nhịp để vẽ lại vòng đếm.
  final Listenable tick;
  final DateTime Function() now;
  final VoidCallback onMenu, onPick;

  /// Null khi không ở chế độ chọn nhiều.
  final bool? selected;

  /// Báo mỗi lần thẻ được chạm, để khung chi tiết đổi theo.
  final VoidCallback? onTouch;

  /// Các việc của thao tác chạm, vuốt và rê chuột. Null thì không có.
  final VoidCallback? onView, onEdit, onTrash;
  final FocusNode? focusNode;

  /// Đang hiện ở khung chi tiết.
  final bool current;
  final Map<String, TagStyle> styles;

  /// Thứ tự trượt vào khi thẻ xuất hiện lần đầu. Null là hiện ngay, dùng khi cuộn lại.
  final int? entrance;

  @override
  State<AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<AccountCard> with SingleTickerProviderStateMixin {
  late final _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  late final _curve = CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic);
  Timer? _enterDelay, _hide, _copiedTimer;
  bool _revealed = false, _copied = false, _pressed = false, _focused = false;
  final _hover = ValueNotifier(false);

  // Mã chỉ tính lại khi sang chu kỳ mới, không phải ở mỗi nhịp vẽ.
  Object? _cacheKey;
  String _code = '', _next = '';
  bool _urgent = false, _soon = false;

  /// Tăng khi chữ trên thẻ thật sự đổi. Nhịp 100 ms chỉ vẽ lại vòng đếm, không dựng lại từng chữ số.
  final _changed = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    widget.tick.addListener(_beat);
    final n = widget.entrance;
    if (n == null || WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) {
      _enter.value = 1;
    } else {
      _enterDelay = Timer(Duration(milliseconds: 35 * min(n, 10)), _enter.forward);
    }
  }

  @override
  void didUpdateWidget(AccountCard old) {
    super.didUpdateWidget(old);
    if (old.tick == widget.tick) return;
    old.tick.removeListener(_beat);
    widget.tick.addListener(_beat);
  }

  @override
  void dispose() {
    widget.tick.removeListener(_beat);
    _changed.dispose();
    _hover.dispose();
    _enterDelay?.cancel();
    _hide?.cancel();
    _copiedTimer?.cancel();
    _curve.dispose();
    _enter.dispose();
    super.dispose();
  }

  void _beat() {
    if (_compute()) _changed.value++;
  }

  /// Trả về true khi có gì khác để hiện.
  bool _compute() {
    final a = widget.account, now = widget.now();
    final step = a.isTimeBased ? now.millisecondsSinceEpoch ~/ (a.period * 1000) : a.counter;
    final left = a.isTimeBased ? remaining(a, now).inMilliseconds : 1 << 30;
    final key = (a.updatedAt, a.counter, step), urgent = left < 5000, soon = left < 10000;
    if (key == _cacheKey && urgent == _urgent && soon == _soon) return false;
    if (key != _cacheKey) {
      _code = generateCode(a, now);
      _next = a.isTimeBased ? generateCode(a, now.add(Duration(seconds: a.period))) : '';
    }
    _cacheKey = key;
    _urgent = urgent;
    _soon = soon;
    return true;
  }

  Future<void> _tap() async {
    if (widget.selected != null) return widget.onPick();
    widget.onTouch?.call();
    final s = context.services.settings;
    if ((s.hideCodes || s.privacy) && !_revealed) {
      setState(() => _revealed = true);
      _hide?.cancel();
      _hide = Timer(const Duration(seconds: 20), () => setState(() => _revealed = false));
      return;
    }
    switch (s.tap) {
      case TapAction.copy:
        await _copy();
      case TapAction.view:
        widget.onView?.call();
      case TapAction.doubleTap:
        context.toast(context.l10n.uiTapDouble);
    }
  }

  Future<void> _copy({bool next = false}) async {
    await copyAccountCode(context, widget.account, next: next);
    if (!mounted) return;
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(milliseconds: 1400), () => setState(() => _copied = false));
  }

  void _pin() => unawaited(context.services.vault.edit([widget.account], (x) => x.copyWith(pinned: !widget.account.pinned)));

  SwipeSpec? _swipe(SwipeAction action) {
    final l = context.l10n, c = context.colors, a = widget.account;
    return switch (action) {
      SwipeAction.copyNext => (icon: Icons.skip_next_outlined, label: l.uiCopyNext, color: c.primary, run: () => unawaited(_copy(next: true))),
      SwipeAction.pin => (icon: a.pinned ? Icons.push_pin : Icons.push_pin_outlined, label: a.pinned ? l.unpin : l.pin, color: c.primary, run: _pin),
      SwipeAction.edit when widget.onEdit != null => (icon: Icons.edit_outlined, label: l.edit, color: c.primary, run: widget.onEdit!),
      SwipeAction.trash when widget.onTrash != null => (icon: Icons.delete_outline, label: l.moveToTrash, color: c.error, run: widget.onTrash!),
      _ => null,
    };
  }

  Widget _trailing(double size) {
    final a = widget.account, c = context.colors, l = context.l10n;
    final Widget child;
    if (widget.selected case final picked?) {
      child = Icon(picked ? Icons.check_circle : Icons.circle_outlined,
          key: ValueKey(picked), size: size * .72, color: picked ? c.primary : c.outline);
    } else if (_copied) {
      child = Icon(Icons.check_circle, key: const ValueKey('copied'), size: size * .8, color: c.primary);
    } else if (a.isTimeBased) {
      child = CodeCountdown(a, widget.tick, widget.now, size: size, ring: context.services.settings.timerStyle == TimerStyle.ring);
    } else {
      child = IconButton(
        tooltip: l.newCode,
        padding: EdgeInsets.zero,
        icon: Icon(Icons.refresh, color: c.primary),
        onPressed: () => context.services.vault.edit([a], (x) => x.copyWith(counter: x.counter + 1)),
      );
    }
    return SizedBox.square(
      dimension: size,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (w, t) => ScaleTransition(scale: Tween(begin: .6, end: 1.0).animate(t), child: FadeTransition(opacity: t, child: w)),
        child: child,
      ),
    );
  }

  Widget _codeRow(double size) {
    final c = context.colors, l = context.l10n, settings = context.services.settings;
    final hidden = (settings.hideCodes || settings.privacy) && !_revealed;
    return ListenableBuilder(
      listenable: _changed,
      builder: (context, _) =>
          CodeText(hidden ? '•' * _code.length : _code, size: size, color: _urgent ? c.error : c.primary, label: hidden ? l.codeHidden : null),
    );
  }

  /// Mã kế tiếp, hiện dần khi mã hiện tại sắp hết hạn. Nằm trên hàng tên để thẻ không đổi chiều cao. Ở lưới
  /// ô thì chiếm luôn chỗ của tên, tức là [instead].
  Widget _nextCode({Widget instead = const SizedBox()}) {
    final a = widget.account, c = context.colors, settings = context.services.settings;
    if (!settings.showNext || settings.compact || !a.isTimeBased || ((settings.hideCodes || settings.privacy) && !_revealed)) return instead;
    return ListenableBuilder(
      listenable: _changed,
      builder: (context, _) {
        if (!_soon) return instead;
        return TweenAnimationBuilder(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 250),
          builder: (_, v, child) => Opacity(opacity: v, child: child),
          child: Semantics(
            label: context.l10n.nextCode(groupCode(_next, settings.grouping)),
            excludeSemantics: true,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.chevron_right, size: 16, color: c.onSurfaceVariant),
              Flexible(
                child: Text(groupCode(_next, settings.grouping),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                    style: context.texts.bodySmall?.copyWith(color: c.onSurfaceVariant, fontWeight: FontWeight.w500)),
              ),
            ]),
          ),
        );
      },
    );
  }

  /// Nút hiện khi rê chuột, nằm đè lên góc thẻ để chữ bên dưới không xê dịch.
  Widget _hoverBar() {
    final a = widget.account, c = context.colors, l = context.l10n;
    Widget button(IconData icon, String tip, VoidCallback go) => IconButton(
        tooltip: tip,
        icon: Icon(icon, size: 17),
        color: c.onSurfaceVariant,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(minimumSize: const Size(30, 28), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        onPressed: go);
    return ValueListenableBuilder(
      valueListenable: _hover,
      builder: (context, on, _) => !on
          ? const SizedBox()
          // Bàn phím và trình đọc màn hình đã có thao tác riêng, xem [build].
          : ExcludeFocus(
              child: ExcludeSemantics(
                child: Material(
                  color: c.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(10),
                  clipBehavior: Clip.antiAlias,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (a.isTimeBased) button(Icons.skip_next_outlined, l.uiCopyNext, () => unawaited(_copy(next: true))),
                    button(a.pinned ? Icons.push_pin : Icons.push_pin_outlined, a.pinned ? l.unpin : l.pin, _pin),
                    if (widget.onEdit case final edit?) button(Icons.edit_outlined, l.edit, edit),
                  ]),
                ),
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _compute();
    final a = widget.account, c = context.colors, l = context.l10n;
    final settings = context.services.settings, layout = settings.layout, compact = layout == CardLayout.compact, grid = layout == CardLayout.grid;
    final picked = widget.selected ?? false, concealed = settings.privacy && !_revealed;
    final scale = settings.codeSize / 100;
    final hasName = a.issuer.isNotEmpty && a.name.isNotEmpty;
    final title = Row(children: [
      Flexible(
        child: Text(concealed ? '••••••••' : a.title.isEmpty ? l.unnamed : a.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.texts.titleSmall?.copyWith(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -.1)),
      ),
      if (a.pinned) ...[
        const SizedBox(width: 6),
        Icon(Icons.push_pin, size: 13, color: c.primary, semanticLabel: l.pinned),
      ],
      // Thẻ gọn không đủ chỗ cho cả tên lẫn biểu tượng nhãn.
      if (!concealed && !compact)
        for (final t in a.tags.take(3))
          if (widget.styles[t].ink(context) case final ink?)
            Padding(padding: const EdgeInsets.only(left: 5), child: Icon(widget.styles[t].iconData, size: 13, color: ink, semanticLabel: t)),
      if (!hasName && !grid) ...[const SizedBox(width: 6), Flexible(child: _nextCode())],
    ]);
    Widget nameText(String text) => Text(text,
        maxLines: 1, overflow: TextOverflow.ellipsis, style: context.texts.bodySmall?.copyWith(color: c.onSurfaceVariant));
    // Chữ lớn thì mã kế tiếp có thể rộng hơn cả hàng: nó được ưu tiên chỗ, nhưng không quá hàng.
    final name = hasName
        ? LayoutBuilder(
            builder: (context, box) => Row(children: [
                  Expanded(child: nameText(concealed ? '•••••••••••' : a.name)),
                  ConstrainedBox(constraints: BoxConstraints(maxWidth: box.maxWidth), child: _nextCode()),
                ]))
        : null;
    final iconSize = compact || grid ? 36.0 : 44.0;
    // Trình đọc màn hình mở bảng thao tác bằng việc riêng của cả thẻ, nên bỏ qua biểu tượng.
    final icon = ExcludeFocus(
      child: ExcludeSemantics(
        child: Tooltip(
        message: l.more,
        child: InkResponse(
            onTap: widget.selected == null ? widget.onMenu : widget.onPick,
            radius: iconSize * .68,
            child: concealed
                ? Container(
                    width: iconSize,
                    height: iconSize,
                    decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(iconSize * .3)),
                    child: Icon(Icons.shield_outlined, size: iconSize * .52, color: c.onSurfaceVariant))
                : ServiceIcon(issuer: a.title, icon: a.icon, size: iconSize)),
      ),
      ),
    );
    final Widget content;
    if (grid) {
      content = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [icon, const Spacer(), _trailing(32)]),
        const SizedBox(height: 10),
        title,
        // Luôn giữ chỗ cho tên, để các ô trong một hàng cao bằng nhau.
        _nextCode(instead: nameText(!hasName ? ' ' : concealed ? '•••••••' : a.name)),
        const SizedBox(height: 6),
        _codeRow(24 * scale),
      ]);
    } else if (compact) {
      content = LayoutBuilder(
          builder: (context, box) => Row(children: [
                icon,
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [title, ?name])),
                const SizedBox(width: 8),
                ConstrainedBox(constraints: BoxConstraints(maxWidth: box.maxWidth * .42), child: _codeRow(21 * scale)),
                const SizedBox(width: 10),
                _trailing(28),
              ]));
    } else {
      content = Row(children: [
        icon,
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            title,
            ?name,
            const SizedBox(height: 6),
            _codeRow(28 * scale),
          ]),
        ),
        const SizedBox(width: 8),
        _trailing(38),
        if (widget.selected == null)
          IconButton(
              tooltip: l.more,
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.more_vert, color: c.onSurfaceVariant),
              onPressed: widget.onMenu)
        else
          const SizedBox(width: 8),
      ]);
    }
    final radius = compact ? 16.0 : 22.0, strong = picked || _focused;
    final brand = settings.brandColor && !concealed ? brandColor(a, dark: Theme.of(context).brightness == Brightness.dark) : null;
    final free = widget.selected == null;
    final card = Material(
      color: picked ? Color.alphaBlend(c.primary.withValues(alpha: .10), c.surfaceContainerLow) : c.surfaceContainerLow,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(
              color: strong ? c.primary : widget.current ? c.primary.withValues(alpha: .55) : c.outlineVariant, width: _focused ? 2 : picked ? 1.4 : 1)),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        Semantics(
          selected: widget.selected,
          label: concealed ? l.uiMasked : null,
          // Thẻ gọn và lưới ô không có nút riêng, trình đọc màn hình vẫn phải tới được mọi thao tác.
          customSemanticsActions: !free
              ? null
              : {
                  CustomSemanticsAction(label: l.more): widget.onMenu,
                  if (a.isTimeBased) CustomSemanticsAction(label: l.uiCopyNext): () => unawaited(_copy(next: true)),
                  CustomSemanticsAction(label: a.pinned ? l.unpin : l.pin): _pin,
                },
          child: InkWell(
            focusNode: widget.focusNode,
            onFocusChange: (on) => setState(() => _focused = on && FocusManager.instance.highlightMode == FocusHighlightMode.traditional),
            onTap: _tap,
            onDoubleTap: free && settings.tap == TapAction.doubleTap ? () => unawaited(_copy()) : null,
            onHighlightChanged: (v) => setState(() => _pressed = v),
            onLongPress: () {
              if (settings.haptic) unawaited(HapticFeedback.selectionClick());
              widget.onPick();
            },
            onSecondaryTap: widget.onMenu,
            child: Padding(
              padding: compact
                  ? const EdgeInsets.fromLTRB(12, 10, 14, 10)
                  : grid
                      ? const EdgeInsets.fromLTRB(14, 14, 12, 13)
                      : const EdgeInsets.fromLTRB(16, 15, 8, 15),
              child: concealed ? ExcludeSemantics(child: content) : content,
            ),
          ),
        ),
        if (brand != null) Positioned(left: 0, top: 0, bottom: 0, width: 4, child: IgnorePointer(child: ColoredBox(color: brand))),
        if (settings.timerStyle == TimerStyle.bar && a.isTimeBased)
          Positioned(left: 0, right: 0, bottom: 0, height: 3, child: IgnorePointer(child: CodeBar(a, widget.tick, widget.now))),
        if (isDesktop && free && !compact && !concealed) Positioned(top: 5, right: 8, child: _hoverBar()),
      ]),
    );
    return FadeTransition(
      opacity: _curve,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, .12), end: Offset.zero).animate(_curve),
        child: AnimatedScale(
          scale: _pressed ? .985 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: MouseRegion(
            onEnter: (_) => _hover.value = true,
            onExit: (_) => _hover.value = false,
            child: SwipeRow(
              radius: radius,
              toRight: free ? _swipe(settings.swipeRight) : null,
              toLeft: free ? _swipe(settings.swipeLeft) : null,
              child: card,
            ),
          ),
        ),
      ),
    );
  }
}

/// Màu của dịch vụ cho vạch ở mép thẻ. Null khi không biết dịch vụ.
Color? brandColor(Account a, {required bool dark}) {
  if (isHiTechCloud(a.title)) return const Color(0xFF0560E8);
  final entry = serviceIcons[a.icon] ?? serviceIcons[guessIcon(a.title)];
  if (entry == null) return null;
  // Màu quá tối thì chìm vào nền tối.
  return dark && entry.color.computeLuminance() < .06 ? const Color(0xFFC3CEDD) : entry.color;
}

/// Chép mã hiện tại của [a] và ghi nhận lượt dùng. [next] là lấy luôn mã kế tiếp. Trả về số giây phải chờ
/// mã đã chép có hiệu lực, 0 là dùng được ngay.
Future<int> takeCode(Settings settings, Vault vault, Account a, {bool next = false}) async {
  var now = clockOf(settings)(), wait = 0;
  if (a.isTimeBased) {
    final left = remaining(a, now).inMilliseconds;
    // Mã sắp hết hạn thì chép luôn mã kế tiếp, vì dán xong là hết hạn. Chu kỳ ngắn thì không để mất quá nửa.
    if (next || left < min(settings.nextEarly * 1000, a.period * 500)) {
      now = now.add(Duration(seconds: a.period));
      wait = (left / 1000).ceil();
    }
  }
  await copyCode(settings, generateCode(a, now));
  await vault.markUsed(a);
  return wait;
}

/// Như [takeCode], kèm thông báo. [leave] là bấm từ màn hình chính, chép xong thì trả người dùng về chỗ cũ.
Future<void> copyAccountCode(BuildContext context, Account a, {bool leave = false, bool next = false}) async {
  final s = context.services, l = context.l10n;
  final wait = await takeCode(s.settings, s.vault, a, next: next);
  if (s.settings.haptic) unawaited(HapticFeedback.lightImpact());
  if (context.mounted) {
    context.toast(wait > 0
        ? l.uiCopiedNext(wait)
        : s.settings.clearClipboard == 0
            ? l.copied
            : l.copiedClears(s.settings.clearClipboard));
  }
  if (leave && Platform.isAndroid) await Future<void>.delayed(const Duration(milliseconds: 900));
  if ((leave && Platform.isAndroid) || s.settings.minimizeOnCopy && (Platform.isAndroid || (hasTray && s.settings.tray))) {
    await Bridge.minimize().catchError((Object e) => debugPrint('minimize: $e'));
  }
}

/// Chia mã thành từng nhóm [size] ký tự cho dễ đọc. Mã 8 số chia 4-4 thay vì 3-3-2.
String groupCode(String code, int size) {
  if (size == 0 || code.length <= 5) return code;
  final n = size == 3 && code.length == 8 ? 4 : size;
  return [for (var i = 0; i < code.length; i += n) code.substring(i, min(i + n, code.length))].join(' ');
}

/// Mã với các chữ số rộng bằng nhau, để không nhảy khi đổi mã. Chữ số nào đổi thì trượt lên.
class CodeText extends StatelessWidget {
  const CodeText(this.code, {super.key, required this.color, this.size = 28, this.label});
  final String code;
  final Color color;
  final double size;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
        // Đọc từng chữ số thay vì đọc thành số hàng trăm nghìn.
        label: label ?? code.split('').join(' '),
        excludeSemantics: true,
        // Cỡ chữ lớn trên màn hình hẹp: thu nhỏ vừa chỗ, không cắt mã.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final ch in groupCode(code, context.services.settings.grouping).split(''))
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(size) * (ch == ' ' ? .32 : .66),
                child: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (w, t) => FadeTransition(
                      opacity: t, child: SlideTransition(position: Tween(begin: const Offset(0, .3), end: Offset.zero).animate(t), child: w)),
                  child: Text(ch,
                      key: ValueKey(ch),
                      textAlign: TextAlign.center,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: TextStyle(fontSize: size, height: 1.15, fontWeight: FontWeight.w600, color: color)),
                ),
              ),
          ]),
        ),
      );
}

/// Vòng đếm ngược tới lúc mã hết hạn. Theo [tick] thì chỉ vẽ lại, không dựng lại widget nào.
class CodeCountdown extends StatelessWidget {
  const CodeCountdown(this.account, this.tick, this.now, {super.key, this.size = 38, this.ring = true});
  final Account account;
  final Listenable tick;
  final DateTime Function() now;
  final double size;

  /// False là chỉ hiện số giây.
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(size),
        painter: _Ring(this, c.primary, c.error, c.surfaceContainerHigh, DefaultTextStyle.of(context).style.fontFamily),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.of, this.color, this.urgent, this.track, this.font) : super(repaint: of.tick);
  final CodeCountdown of;
  final Color color, urgent, track;
  final String? font;

  // Chữ số chỉ xếp lại khi sang giây khác.
  (int, Color)? _shown;
  ui.Paragraph? _text;

  @override
  void paint(Canvas canvas, Size size) {
    final left = remaining(of.account, of.now()).inMilliseconds, part = left / (of.account.period * 1000);
    final ink = left < 5000 ? urgent : color, second = (left / 1000).ceil();
    if ((second, ink) != _shown) {
      _shown = (second, ink);
      _text = (ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: TextAlign.center, fontFamily: font, maxLines: 1))
            ..pushStyle(ui.TextStyle(color: ink, fontFamily: font, fontSize: size.width * (of.ring ? .32 : .46), fontWeight: FontWeight.w600))
            ..addText('$second'))
          .build()
        ..layout(ui.ParagraphConstraints(width: size.width));
    }
    canvas.drawParagraph(_text!, Offset(0, (size.height - _text!.height) / 2));
    if (!of.ring) return;
    final width = max(2.4, size.width * .075);
    final r = (Offset.zero & size).deflate(width / 2 + .5);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(r, 0, 2 * pi, false, p);
    // Vòng vơi dần theo chiều kim đồng hồ.
    canvas.drawArc(r, -pi / 2 + 2 * pi * (1 - part), 2 * pi * part, false, p..color = ink);
  }

  @override
  bool shouldRepaint(_Ring old) => true;
}

/// Thanh đếm ngược chạy hết bề ngang thẻ.
class CodeBar extends StatelessWidget {
  const CodeBar(this.account, this.tick, this.now, {super.key});
  final Account account;
  final Listenable tick;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _Bar(this, context.colors.primary, context.colors.error, context.colors.surfaceContainerHigh)));
}

class _Bar extends CustomPainter {
  _Bar(this.of, this.color, this.urgent, this.track) : super(repaint: of.tick);
  final CodeBar of;
  final Color color, urgent, track;

  @override
  void paint(Canvas canvas, Size size) {
    final left = remaining(of.account, of.now()).inMilliseconds;
    canvas.drawRect(Offset.zero & size, Paint()..color = track);
    canvas.drawRect(Offset.zero & Size(size.width * left / (of.account.period * 1000), size.height), Paint()..color = left < 5000 ? urgent : color);
  }

  @override
  bool shouldRepaint(_Bar old) => true;
}
