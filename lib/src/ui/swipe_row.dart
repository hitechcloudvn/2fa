import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'common.dart';

/// Việc làm khi vuốt một thẻ.
typedef SwipeSpec = ({IconData icon, String label, Color color, VoidCallback run});

/// Vuốt ngang bằng ngón tay để làm nhanh một việc. Thẻ chỉ hé ra rồi về chỗ cũ, không bay khỏi màn hình như
/// [Dismissible], vì phần lớn thao tác không xoá thẻ. Chuột không kéo được, để khỏi vướng khi bấm.
class SwipeRow extends StatefulWidget {
  const SwipeRow({super.key, required this.child, required this.radius, this.toRight, this.toLeft});
  final Widget child;
  final double radius;
  final SwipeSpec? toRight, toLeft;

  @override
  State<SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<SwipeRow> with SingleTickerProviderStateMixin {
  /// Kéo quá chừng này thì buông tay là làm.
  static const _reach = 72.0;
  late final _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 220))..addListener(_settle);
  final _dx = ValueNotifier(0.0);
  double _raw = 0, _from = 0;

  void _settle() => _dx.value = _from * (1 - Curves.easeOutCubic.transform(_back.value));

  @override
  void dispose() {
    _back.dispose();
    _dx.dispose();
    super.dispose();
  }

  void _move(DragUpdateDetails d) {
    _raw += d.delta.dx;
    final allowed = (_raw > 0 ? widget.toRight : widget.toLeft) != null;
    // Quá ngưỡng thì nặng tay dần, để biết là đã đủ.
    final far = _raw.abs(), pull = !allowed ? 0.0 : far <= _reach ? far : _reach + (far - _reach) * .25;
    final before = _dx.value.abs() >= _reach, next = pull * _raw.sign;
    if (!before && next.abs() >= _reach && context.services.settings.haptic) unawaited(HapticFeedback.selectionClick());
    _dx.value = next;
  }

  void _end([DragEndDetails? _]) {
    final dx = _dx.value;
    _raw = 0;
    _from = dx;
    MediaQuery.disableAnimationsOf(context) ? _dx.value = 0 : unawaited(_back.forward(from: 0));
    if (dx.abs() >= _reach) (dx > 0 ? widget.toRight : widget.toLeft)?.run();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.toRight == null && widget.toLeft == null) return widget.child;
    return RawGestureDetector(
      gestures: {
        HorizontalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
            () => HorizontalDragGestureRecognizer(supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus}),
            (r) => r
              ..onStart = (_) {
                _back.stop();
                _raw = 0;
              }
              ..onUpdate = _move
              ..onEnd = _end
              ..onCancel = _end),
      },
      excludeFromSemantics: true,
      child: ValueListenableBuilder(
        valueListenable: _dx,
        child: widget.child,
        builder: (context, dx, child) {
          final spec = dx > 0 ? widget.toRight : widget.toLeft, ready = dx.abs() >= _reach;
          return Stack(children: [
            if (dx != 0 && spec != null)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(color: spec.color.withValues(alpha: ready ? .26 : .12), borderRadius: BorderRadius.circular(widget.radius)),
                  child: Align(
                    alignment: dx > 0 ? Alignment.centerLeft : Alignment.centerRight,
                    child: SizedBox(
                      width: _reach,
                      child: Icon(spec.icon, color: spec.color, size: ready ? 28 : 22, semanticLabel: spec.label),
                    ),
                  ),
                ),
              ),
            Transform.translate(offset: Offset(dx, 0), child: child),
          ]);
        },
      ),
    );
  }
}
