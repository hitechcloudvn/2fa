import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/settings.dart';
import '../data/vault.dart';
import '../platform/bridge.dart';
import 'common.dart';
import 'service_icon.dart';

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
  });
  final Account account;

  /// Báo nhịp để vẽ lại vòng đếm.
  final Listenable tick;
  final DateTime Function() now;
  final VoidCallback onMenu, onPick;

  /// Null khi không ở chế độ chọn nhiều.
  final bool? selected;

  /// Thứ tự trượt vào khi thẻ xuất hiện lần đầu. Null là hiện ngay, dùng khi cuộn lại.
  final int? entrance;

  @override
  State<AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<AccountCard> with SingleTickerProviderStateMixin {
  late final _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  late final _curve = CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic);
  Timer? _enterDelay, _hide, _copiedTimer;
  bool _revealed = false, _copied = false, _pressed = false;

  // Mã chỉ tính lại khi sang chu kỳ mới, không phải ở mỗi nhịp vẽ.
  Object? _cacheKey;
  String _code = '', _next = '';

  @override
  void initState() {
    super.initState();
    final n = widget.entrance;
    if (n == null || WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) {
      _enter.value = 1;
    } else {
      _enterDelay = Timer(Duration(milliseconds: 35 * min(n, 10)), _enter.forward);
    }
  }

  @override
  void dispose() {
    _enterDelay?.cancel();
    _hide?.cancel();
    _copiedTimer?.cancel();
    _curve.dispose();
    _enter.dispose();
    super.dispose();
  }

  void _compute() {
    final a = widget.account, now = widget.now();
    final step = a.isTimeBased ? now.millisecondsSinceEpoch ~/ (a.period * 1000) : a.counter;
    final key = (a.updatedAt, a.counter, step);
    if (key == _cacheKey) return;
    _cacheKey = key;
    _code = generateCode(a, now);
    _next = a.isTimeBased ? generateCode(a, now.add(Duration(seconds: a.period))) : '';
  }

  Future<void> _tap() async {
    if (widget.selected != null) return widget.onPick();
    final s = context.services;
    if (s.settings.hideCodes && !_revealed) {
      setState(() => _revealed = true);
      _hide = Timer(const Duration(seconds: 20), () => setState(() => _revealed = false));
      return;
    }
    await copyAccountCode(context, widget.account);
    if (!mounted) return;
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(milliseconds: 1400), () => setState(() => _copied = false));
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
      child = CodeCountdown(a, widget.tick, widget.now, size: size);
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
    final a = widget.account, c = context.colors, l = context.l10n, settings = context.services.settings;
    final hidden = settings.hideCodes && !_revealed;
    return ListenableBuilder(
      listenable: widget.tick,
      builder: (context, _) {
        _compute();
        final left = a.isTimeBased ? remaining(a, widget.now()).inMilliseconds : 1 << 30;
        return CodeText(hidden ? '•' * _code.length : _code,
            size: size, color: left < 5000 ? c.error : c.primary, label: hidden ? l.codeHidden : null);
      },
    );
  }

  /// Mã kế tiếp, hiện dần khi mã hiện tại sắp hết hạn. Nằm trên hàng tên để thẻ không đổi chiều cao.
  Widget _nextCode() {
    final a = widget.account, c = context.colors, settings = context.services.settings;
    if (!settings.showNext || settings.compact || !a.isTimeBased || (settings.hideCodes && !_revealed)) return const SizedBox();
    return ListenableBuilder(
      listenable: widget.tick,
      builder: (context, _) {
        if (remaining(a, widget.now()).inMilliseconds >= 10000) return const SizedBox();
        _compute();
        return TweenAnimationBuilder(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 250),
          builder: (_, v, child) => Opacity(opacity: v, child: child),
          child: Semantics(
            label: context.l10n.nextCode(groupCode(_next, settings.grouping)),
            excludeSemantics: true,
            // Chữ to trên máy hẹp: thu nhỏ vừa chỗ chứ không tràn ra ngoài thẻ.
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 84),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.chevron_right, size: 16, color: c.onSurfaceVariant),
                  Text(groupCode(_next, settings.grouping),
                      style: context.texts.bodySmall?.copyWith(color: c.onSurfaceVariant, fontWeight: FontWeight.w500)),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.account, c = context.colors, l = context.l10n;
    final settings = context.services.settings, compact = settings.compact, picked = widget.selected ?? false;
    final scale = settings.codeSize / 100;
    final hasName = a.issuer.isNotEmpty && a.name.isNotEmpty;
    final title = Row(children: [
      Flexible(
        child: Text(a.title.isEmpty ? l.unnamed : a.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.texts.titleSmall?.copyWith(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -.1)),
      ),
      if (a.pinned) ...[
        const SizedBox(width: 6),
        Icon(Icons.push_pin, size: 13, color: c.primary, semanticLabel: l.pinned),
      ],
      if (!hasName) ...[const SizedBox(width: 6), _nextCode()],
    ]);
    final name = hasName
        ? Row(children: [
            Expanded(
                child: Text(a.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodySmall?.copyWith(color: c.onSurfaceVariant))),
            _nextCode(),
          ])
        : null;
    // Thẻ thường đã có nút "Thêm" ở cuối nên trình đọc màn hình bỏ qua biểu tượng; thẻ gọn thì đây là lối duy nhất.
    final icon = ExcludeSemantics(
      excluding: !compact || widget.selected != null,
      child: Tooltip(
        message: l.more,
        child: InkResponse(
            onTap: widget.selected == null ? widget.onMenu : widget.onPick,
            radius: compact ? 24 : 30,
            child: ServiceIcon(issuer: a.title, icon: a.icon, size: compact ? 36 : 44)),
      ),
    );
    final content = compact
        ? LayoutBuilder(
            builder: (context, box) => Row(children: [
            icon,
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [title, ?name])),
            const SizedBox(width: 8),
            ConstrainedBox(constraints: BoxConstraints(maxWidth: box.maxWidth * .42), child: _codeRow(21 * scale)),
            const SizedBox(width: 10),
            _trailing(28),
          ]))
        : Row(children: [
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
    return FadeTransition(
      opacity: _curve,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, .12), end: Offset.zero).animate(_curve),
        child: AnimatedScale(
          scale: _pressed ? .985 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: Material(
            color: picked ? Color.alphaBlend(c.primary.withValues(alpha: .10), c.surfaceContainerLow) : c.surfaceContainerLow,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(compact ? 16 : 22),
                side: BorderSide(color: picked ? c.primary : c.outlineVariant, width: picked ? 1.4 : 1)),
            clipBehavior: Clip.antiAlias,
            child: Semantics(
              selected: widget.selected,
              child: InkWell(
                onTap: _tap,
                onHighlightChanged: (v) => setState(() => _pressed = v),
                onLongPress: () {
                  unawaited(HapticFeedback.selectionClick());
                  widget.onPick();
                },
                onSecondaryTap: widget.onMenu,
                child: Padding(
                  padding: compact ? const EdgeInsets.fromLTRB(12, 10, 14, 10) : const EdgeInsets.fromLTRB(16, 15, 8, 15),
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Chép mã hiện tại của [a] và ghi nhận lượt dùng.
Future<void> takeCode(Settings settings, Vault vault, Account a) async {
  var now = clockOf(settings)();
  // Mã chỉ còn dưới 2 giây thì chép luôn mã kế tiếp, vì dán xong là hết hạn.
  if (a.isTimeBased && remaining(a, now).inMilliseconds < 2000) now = now.add(Duration(seconds: a.period));
  await copyCode(settings, generateCode(a, now));
  await vault.markUsed(a);
}

/// Như [takeCode], kèm thông báo. [leave] là bấm từ màn hình chính, chép xong thì trả người dùng về chỗ cũ.
Future<void> copyAccountCode(BuildContext context, Account a, {bool leave = false}) async {
  final s = context.services, l = context.l10n;
  await takeCode(s.settings, s.vault, a);
  unawaited(HapticFeedback.lightImpact());
  if (context.mounted) {
    context.toast(s.settings.clearClipboard == 0 ? l.copied : l.copiedClears(s.settings.clearClipboard));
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

/// Vòng đếm ngược tới lúc mã hết hạn.
class CodeCountdown extends StatelessWidget {
  const CodeCountdown(this.account, this.tick, this.now, {super.key, this.size = 38});
  final Account account;
  final Listenable tick;
  final DateTime Function() now;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: tick,
        builder: (context, _) {
          final left = remaining(account, now());
          final color = left.inMilliseconds < 5000 ? c.error : c.primary;
          return ExcludeSemantics(
            child: SizedBox.square(
              dimension: size,
              child: CustomPaint(
                painter: _Ring(left.inMilliseconds / (account.period * 1000), color, c.surfaceContainerHigh),
                child: Center(
                  child: Text('${(left.inMilliseconds / 1000).ceil()}',
                      textScaler: TextScaler.noScaling, style: TextStyle(fontSize: size * .32, fontWeight: FontWeight.w600, color: color)),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.part, this.color, this.track);
  final double part;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final width = max(2.4, size.width * .075);
    final r = (Offset.zero & size).deflate(width / 2 + .5);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(r, 0, 2 * pi, false, p);
    // Vòng vơi dần theo chiều kim đồng hồ.
    canvas.drawArc(r, -pi / 2 + 2 * pi * (1 - part), 2 * pi * part, false, p..color = color);
  }

  @override
  bool shouldRepaint(_Ring old) => old.part != part || old.color != color || old.track != track;
}
