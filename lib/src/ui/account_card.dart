import 'dart:math';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import 'common.dart';
import 'service_icon.dart';

/// Thẻ một tài khoản: biểu tượng, tên, mã và vòng đếm ngược.
class AccountCard extends StatefulWidget {
  const AccountCard({super.key, required this.account, required this.tick, required this.now, required this.onMenu});
  final Account account;

  /// Báo nhịp để vẽ lại vòng đếm.
  final Listenable tick;
  final DateTime Function() now;
  final VoidCallback onMenu;

  @override
  State<AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<AccountCard> {
  bool _revealed = false;

  // Mã chỉ tính lại khi sang chu kỳ mới, không phải ở mỗi nhịp vẽ.
  Object? _cacheKey;
  String _code = '', _next = '';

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
    final s = context.services, l = context.l10n;
    if (s.settings.hideCodes && !_revealed) {
      setState(() => _revealed = true);
      Future<void>.delayed(const Duration(seconds: 20), () {
        if (mounted) setState(() => _revealed = false);
      });
      return;
    }
    _compute();
    // Mã chỉ còn dưới 2 giây thì chép luôn mã kế tiếp, vì dán xong là hết hạn.
    final useNext = widget.account.isTimeBased && remaining(widget.account, widget.now()).inMilliseconds < 2000;
    await copyCode(s.settings, useNext ? _next : _code);
    if (!mounted) return;
    context.toast(s.settings.clearClipboard == 0 ? l.copied : l.copiedClears(s.settings.clearClipboard));
    await s.vault.markUsed(widget.account);
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.account, c = context.colors, l = context.l10n;
    final settings = context.services.settings;
    final hidden = settings.hideCodes && !_revealed;
    return Material(
      color: c.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _tap,
        onLongPress: widget.onMenu,
        onSecondaryTap: widget.onMenu,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Row(children: [
            ServiceIcon(issuer: a.title, icon: a.icon),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Flexible(
                    child: Text(a.title.isEmpty ? l.unnamed : a.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: context.texts.titleSmall?.copyWith(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                  if (a.pinned) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.push_pin, size: 14, color: c.primary, semanticLabel: l.pinned),
                  ],
                ]),
                if (a.issuer.isNotEmpty && a.name.isNotEmpty)
                  Text(a.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: context.texts.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                const SizedBox(height: 6),
                ListenableBuilder(
                  listenable: widget.tick,
                  builder: (context, _) {
                    _compute();
                    final urgent = a.isTimeBased && remaining(a, widget.now()).inMilliseconds < 5000;
                    return Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 4, children: [
                      CodeText(hidden ? '•' * _code.length : _code, color: urgent ? c.error : c.primary, label: hidden ? l.codeHidden : null),
                      if (settings.showNext && !hidden && a.isTimeBased)
                        AnimatedOpacity(
                          opacity: remaining(a, widget.now()).inMilliseconds < 10000 ? 1 : 0,
                          duration: const Duration(milliseconds: 250),
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Semantics(
                              label: l.nextCode(_group(_next)),
                              excludeSemantics: true,
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(Icons.chevron_right, size: 16, color: c.onSurfaceVariant),
                                Text(_group(_next), style: context.texts.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                              ]),
                            ),
                          ),
                        ),
                    ]);
                  },
                ),
              ]),
            ),
            if (a.isTimeBased)
              Padding(padding: const EdgeInsets.only(left: 8), child: _Countdown(a, widget.tick, widget.now))
            else
              IconButton(
                tooltip: l.newCode,
                icon: Icon(Icons.refresh, color: c.primary),
                onPressed: () => context.services.vault.update(a.copyWith(counter: a.counter + 1)),
              ),
            IconButton(tooltip: l.more, visualDensity: VisualDensity.compact, icon: Icon(Icons.more_vert, color: c.onSurfaceVariant), onPressed: widget.onMenu),
          ]),
        ),
      ),
    );
  }
}

String _group(String code) {
  final cut = code.length <= 5 ? code.length : (code.length == 8 ? 4 : 3);
  return cut >= code.length ? code : '${code.substring(0, cut)} ${code.substring(cut)}';
}

/// Mã với các chữ số rộng bằng nhau, để không nhảy khi đổi mã.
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
          for (final ch in _group(code).split(''))
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(size) * (ch == ' ' ? .32 : .66),
              child: Text(ch,
                  textAlign: TextAlign.center,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: TextStyle(fontSize: size, height: 1.15, fontWeight: FontWeight.w600, color: color)),
            ),
          ]),
        ),
      );
}

class _Countdown extends StatelessWidget {
  const _Countdown(this.account, this.tick, this.now);
  final Account account;
  final Listenable tick;
  final DateTime Function() now;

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
              dimension: 38,
              child: CustomPaint(
                painter: _Ring(left.inMilliseconds / (account.period * 1000), color, c.surfaceContainerHigh),
                child: Center(
                  child: Text('${(left.inMilliseconds / 1000).ceil()}',
                      textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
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
    final r = Offset.zero & size;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(r.deflate(2), 0, 2 * pi, false, p);
    // Vòng vơi dần theo chiều kim đồng hồ.
    canvas.drawArc(r.deflate(2), -pi / 2 + 2 * pi * (1 - part), 2 * pi * part, false, p..color = color);
  }

  @override
  bool shouldRepaint(_Ring old) => old.part != part || old.color != color || old.track != track;
}
