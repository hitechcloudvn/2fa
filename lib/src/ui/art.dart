import 'dart:math';

import 'package:flutter/material.dart';

/// Các hình minh hoạ của ứng dụng.
enum ArtKind { welcome, empty, search, scan, lock, hidden, trash, pair, backup, nfc, nearby, done }

/// Hình minh hoạ vẽ bằng mã thay cho tệp ảnh: theo màu nhấn và giao diện sáng tối đang chọn, nét ở mọi cỡ màn
/// hình, và không làm tệp cài nặng thêm. Chỉ để trang trí nên trình đọc màn hình bỏ qua.
class Art extends StatelessWidget {
  const Art(this.kind, {super.key, this.size = 180, this.animate = true});
  final ArtKind kind;

  /// Chiều rộng. Chiều cao bằng 5/6 chiều rộng.
  final double size;

  /// Hiện dần một lần khi mở trang. Người dùng tắt hiệu ứng trong hệ điều hành thì hiện ngay.
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    Widget paint(double t) =>
        ExcludeSemantics(child: RepaintBoundary(child: CustomPaint(size: Size(size, size * 5 / 6), painter: ArtPainter(kind, c, t))));
    if (!animate || MediaQuery.disableAnimationsOf(context)) return paint(1);
    return TweenAnimationBuilder<double>(
      key: ValueKey(kind),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (_, t, _) => paint(t),
    );
  }
}

/// Mọi hình vẽ trên khung 240 x 200, rồi mới phóng theo cỡ thật.
class ArtPainter extends CustomPainter {
  ArtPainter(this.kind, this.colors, [this.t = 1]);
  final ArtKind kind;
  final ColorScheme colors;
  final double t;

  static const _frame = Size(240, 200);
  late Canvas _c;

  bool get _dark => colors.brightness == Brightness.dark;
  Color get _ink => colors.primary;
  Color get _card => _dark ? colors.surfaceContainerHigh : colors.surfaceContainerLowest;
  Color _tint(double amount) => Color.lerp(_card, _ink, amount)!;
  Color get _line => _tint(_dark ? .34 : .30);
  Color get _soft => _tint(_dark ? .26 : .16);

  @override
  bool shouldRepaint(ArtPainter old) => old.kind != kind || old.colors != colors || old.t != t;

  @override
  void paint(Canvas canvas, Size size) {
    _c = canvas;
    canvas.save();
    canvas.scale(size.width / _frame.width, size.height / _frame.height);
    _backdrop();
    canvas.save();
    // Hình trồi nhẹ lên lúc mở trang.
    canvas.translate(0, 10 * (1 - t));
    switch (kind) {
      case ArtKind.welcome:
        _welcome();
      case ArtKind.empty:
        _empty();
      case ArtKind.search:
        _search();
      case ArtKind.scan:
        _scan();
      case ArtKind.lock:
        _lock();
      case ArtKind.hidden:
        _hidden();
      case ArtKind.trash:
        _trash();
      case ArtKind.pair:
        _pair();
      case ArtKind.backup:
        _backup();
      case ArtKind.nfc:
        _nfc();
      case ArtKind.nearby:
        _nearby();
      case ArtKind.done:
        _done();
    }
    canvas.restore();
    canvas.restore();
  }

  // Nét chung.

  Paint _fill(Color color) => Paint()..color = color;
  Paint _stroke(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Paint _shade(Rect r) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color.lerp(_ink, Colors.white, _dark ? .12 : .22)!, _ink],
    ).createShader(r);

  RRect _box(double x, double y, double w, double h, double r) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

  void _backdrop() {
    final blob = Path()
      ..moveTo(34, 118)
      ..cubicTo(20, 66, 62, 22, 112, 26)
      ..cubicTo(150, 8, 208, 30, 212, 82)
      ..cubicTo(236, 128, 196, 176, 146, 172)
      ..cubicTo(104, 192, 44, 176, 34, 118)
      ..close();
    _c.drawPath(blob, _fill(_ink.withValues(alpha: (_dark ? .13 : .08) * t)));
    for (final (x, y, r) in const [(26.0, 58.0, 3.5), (217.0, 142.0, 4.5), (200.0, 30.0, 3.0), (44.0, 170.0, 2.5)]) {
      _c.drawCircle(Offset(x, y), r * t, _fill(_ink.withValues(alpha: .38)));
    }
    final plus = _stroke(_ink.withValues(alpha: .38 * t), 2.4);
    for (final (x, y) in const [(222.0, 58.0), (18.0, 138.0)]) {
      _c.drawLine(Offset(x - 5, y), Offset(x + 5, y), plus);
      _c.drawLine(Offset(x, y - 5), Offset(x, y + 5), plus);
    }
  }

  void _panel(RRect r, {Color? color}) {
    _c.drawRRect(r.shift(const Offset(0, 5)), _fill(Colors.black.withValues(alpha: _dark ? .22 : .06)));
    _c.drawRRect(r, _fill(color ?? _card));
    _c.drawRRect(r, _stroke(_line, 2));
  }

  void _bar(double x, double y, double w, [Color? color, double h = 6]) => _c.drawRRect(_box(x, y, w, h, h / 2), _fill(color ?? _soft));

  /// Vòng đếm giờ, giống trên biểu tượng ứng dụng và cạnh mỗi mã.
  void _ring(Offset at, double r, double width, {double part = .72}) {
    _c.drawCircle(at, r, _stroke(_soft, width));
    _c.drawArc(Rect.fromCircle(center: at, radius: r), -pi / 2, 2 * pi * part * t, false, _stroke(_ink, width));
  }

  /// Dấu tròn ở góc, có viền cùng màu nền để tách khỏi hình phía sau.
  void _badge(Offset at, void Function(Paint pen) glyph, {double r = 19}) {
    _c.save();
    _c.translate(at.dx, at.dy);
    _c.scale(.6 + .4 * t);
    _c.drawCircle(Offset.zero, r + 4, _fill(_card));
    _c.drawCircle(Offset.zero, r, _shade(Rect.fromCircle(center: Offset.zero, radius: r)));
    glyph(_stroke(colors.onPrimary, 3.6));
    _c.restore();
  }

  void _tick(Paint pen, [double k = 1]) => _c.drawPath(
      Path()
        ..moveTo(-8 * k, .5 * k)
        ..lineTo(-2.5 * k, 6 * k)
        ..lineTo(8 * k, -5.5 * k),
      pen);

  /// Một dòng tài khoản: ô biểu tượng, tên, mã.
  void _row(double x, double y, double w, {bool strong = false}) {
    _panel(_box(x, y, w, 40, 12));
    final icon = _box(x + 9, y + 9, 22, 22, 7);
    _c.drawRRect(icon, strong ? _shade(icon.outerRect) : _fill(_soft));
    _bar(x + 40, y + 11, w * .30);
    _bar(x + 40, y + 23, w * .42, strong ? _ink : _line, 7);
    _ring(Offset(x + w - 17, y + 20), 7, 3, part: strong ? .72 : .35);
  }

  void _phone(double x, double y, {double w = 58, double h = 104}) {
    _panel(_box(x, y, w, h, 13));
    _bar(x + w / 2 - 8, y + 8, 16, _line, 4);
  }

  Path _shield(Offset at, double k) => Path()
    ..moveTo(at.dx, at.dy - 46 * k)
    ..cubicTo(at.dx + 14 * k, at.dy - 36 * k, at.dx + 27 * k, at.dy - 32 * k, at.dx + 40 * k, at.dy - 31 * k)
    ..cubicTo(at.dx + 42 * k, at.dy + 8 * k, at.dx + 28 * k, at.dy + 34 * k, at.dx, at.dy + 47 * k)
    ..cubicTo(at.dx - 28 * k, at.dy + 34 * k, at.dx - 42 * k, at.dy + 8 * k, at.dx - 40 * k, at.dy - 31 * k)
    ..cubicTo(at.dx - 27 * k, at.dy - 32 * k, at.dx - 14 * k, at.dy - 36 * k, at.dx, at.dy - 46 * k)
    ..close();

  void _padlock(Offset at, double k, {Color? hole}) {
    _c.save();
    _c.translate(at.dx, at.dy);
    _c.scale(k);
    _c.drawPath(
        Path()
          ..moveTo(-17, -4)
          ..lineTo(-17, -17)
          ..arcToPoint(const Offset(17, -17), radius: const Radius.circular(17))
          ..lineTo(17, -4),
        _stroke(_tint(.62), 8));
    final body = _box(-28, -6, 56, 44, 12);
    _c.drawRRect(body, _shade(body.outerRect));
    final p = _fill(hole ?? colors.onPrimary);
    _c.drawCircle(const Offset(0, 12), 5.4, p);
    _c.drawRRect(_box(-2.4, 13, 4.8, 13, 2.4), p);
    _c.restore();
  }

  void _waves(Offset at, double angle, {int count = 3, double from = 11, double step = 10}) {
    for (var i = 0; i < count; i++) {
      final a = (1 - i * .27) * (t * 1.6 - i * .3).clamp(0.0, 1.0);
      _c.drawArc(Rect.fromCircle(center: at, radius: from + i * step), angle - .72, 1.44, false, _stroke(_ink.withValues(alpha: a), 4));
    }
  }

  // Từng hình.

  void _welcome() {
    const at = Offset(120, 100);
    _ring(at, 72, 9);
    final shield = _shield(at.translate(0, 1), 1.02);
    _c.drawPath(shield.shift(const Offset(0, 5)), _fill(Colors.black.withValues(alpha: _dark ? .22 : .07)));
    _c.drawPath(shield, _shade(shield.getBounds()));
    final code = _box(85, 86, 70, 28, 9);
    _c.drawRRect(code, _fill(_card));
    for (var i = 0; i < 6; i++) {
      _c.drawCircle(Offset(96 + i * 8.4 + (i > 2 ? 6 : 0), 100), 2.9, _fill(_ink));
    }
  }

  void _empty() {
    _c.save();
    _c.translate(120, 100);
    _c.scale(.94 + .06 * t);
    _c.translate(-120, -100);
    _row(66, 40, 124);
    _row(50, 78, 140, strong: true);
    final slot = _box(66, 126, 124, 40, 12);
    _dashed(Path()..addRRect(slot), _stroke(_line, 2.4));
    _c.restore();
    _badge(const Offset(128, 146), (pen) {
      _c.drawLine(const Offset(-7, 0), const Offset(7, 0), pen);
      _c.drawLine(const Offset(0, -7), const Offset(0, 7), pen);
    }, r: 17);
  }

  void _search() {
    _row(42, 46, 128);
    _row(42, 94, 128);
    const at = Offset(152, 104);
    _c.drawLine(at.translate(26, 26), at.translate(46, 46), _stroke(_tint(.62), 13));
    _c.drawCircle(at, 34, _fill(_card.withValues(alpha: .94)));
    _c.drawCircle(at, 34, _stroke(_ink, 7));
    for (final x in const [-12.0, 0.0, 12.0]) {
      _c.drawCircle(at.translate(x, 0), 3.4, _fill(_line));
    }
  }

  void _scan() {
    _panel(_box(74, 54, 92, 92, 14));
    // Hoa văn giống mã QR nhưng không phải mã thật, máy quét không đọc ra gì.
    void eye(double x, double y) {
      _c.drawRRect(_box(x, y, 22, 22, 6), _stroke(_ink, 5));
      _c.drawRRect(_box(x + 7, y + 7, 8, 8, 2.5), _fill(_ink));
    }

    eye(87, 67);
    eye(131, 67);
    eye(87, 111);
    for (final (x, y) in const [(118, 66), (118, 80), (131, 111), (145, 111), (118, 94), (90, 98), (104, 98), (145, 98), (131, 125), (118, 125), (145, 127)]) {
      _c.drawRRect(_box(x.toDouble(), y.toDouble(), 8, 8, 2.5), _fill(_tint(.62)));
    }
    final pen = _stroke(_ink, 7);
    for (final (sx, sy) in const [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)]) {
      _c.drawPath(
          Path()
            ..moveTo(120 + sx * 66, 100 + sy * 42)
            ..lineTo(120 + sx * 66, 100 + sy * 52)
            ..quadraticBezierTo(120 + sx * 66, 100 + sy * 66, 120 + sx * 52, 100 + sy * 66)
            ..lineTo(120 + sx * 42, 100 + sy * 66),
          pen);
    }
    final y = 56 + 44 * t;
    _c.drawLine(Offset(60, y), Offset(180, y), _stroke(_ink.withValues(alpha: .55), 3.4));
  }

  void _lock() {
    const at = Offset(120, 100);
    _ring(at, 70, 9);
    _padlock(at.translate(0, -6), 1.28);
  }

  void _hidden() {
    _row(58, 44, 124);
    _row(58, 126, 124);
    final eye = Path()
      ..moveTo(64, 100)
      ..quadraticBezierTo(120, 44, 176, 100)
      ..quadraticBezierTo(120, 156, 64, 100)
      ..close();
    _c.drawPath(eye, _fill(_card));
    _c.drawPath(eye, _stroke(_ink, 7));
    _c.drawCircle(const Offset(120, 100), 16, _shade(Rect.fromCircle(center: const Offset(120, 100), radius: 16)));
    final end = Offset.lerp(const Offset(80, 62), const Offset(160, 138), t)!;
    _c.drawLine(const Offset(80, 62), end, _stroke(_card, 17));
    _c.drawLine(const Offset(80, 62), end, _stroke(_ink, 7));
  }

  void _trash() {
    final bin = Path()
      ..moveTo(86, 80)
      ..lineTo(154, 80)
      ..lineTo(148, 150)
      ..quadraticBezierTo(147, 160, 137, 160)
      ..lineTo(103, 160)
      ..quadraticBezierTo(93, 160, 92, 150)
      ..close();
    _c.drawPath(bin.shift(const Offset(0, 5)), _fill(Colors.black.withValues(alpha: _dark ? .22 : .06)));
    _c.drawPath(bin, _fill(_card));
    _c.drawPath(bin, _stroke(_ink, 6));
    for (final x in const [107.0, 120.0, 133.0]) {
      _c.drawLine(Offset(x, 98), Offset(120 + (x - 120) * .9, 142), _stroke(_line, 5));
    }
    _c.save();
    _c.translate(84, 70);
    _c.rotate(-.26 * t);
    final lid = _box(-6, -7, 84, 13, 6.5);
    _c.drawPath(
        Path()
          ..moveTo(26, -9)
          ..lineTo(28, -17)
          ..lineTo(46, -17)
          ..lineTo(48, -9),
        _stroke(_tint(.62), 6));
    _c.drawRRect(lid, _shade(lid.outerRect));
    _c.restore();
    for (final (x, y, r) in const [(172.0, 70.0, 9.0), (186.0, 92.0, 5.0), (62.0, 62.0, 6.0)]) {
      _sparkle(Offset(x, y), r * t);
    }
  }

  void _pair() {
    // Máy tính bên trái, điện thoại bên phải.
    _panel(_box(28, 62, 108, 70, 11));
    _c.drawRRect(_box(18, 134, 128, 9, 4.5), _fill(_tint(.62)));
    _bar(42, 78, 46);
    _bar(42, 92, 64, _ink, 8);
    _bar(42, 108, 36);
    _phone(158, 50, w: 56, h: 102);
    _bar(169, 74, 34);
    _bar(169, 88, 26, _ink, 8);
    _bar(169, 104, 30);
    _badge(const Offset(147, 104), (pen) => _tick(pen, .95), r: 17);
  }

  void _backup() {
    final cloud = Path()
      ..moveTo(74, 128)
      ..arcToPoint(const Offset(74, 84), radius: const Radius.circular(22))
      ..arcToPoint(const Offset(134, 68), radius: const Radius.circular(34))
      ..arcToPoint(const Offset(164, 128), radius: const Radius.circular(27))
      ..close();
    _c.drawPath(cloud.shift(const Offset(0, 5)), _fill(Colors.black.withValues(alpha: _dark ? .22 : .06)));
    _c.drawPath(cloud, _fill(_card));
    _c.drawPath(cloud, _stroke(_ink, 6));
    final up = 6 * (1 - t);
    _c.drawPath(
        Path()
          ..moveTo(112, 115 + up)
          ..lineTo(112, 84 + up)
          ..moveTo(99, 96 + up)
          ..lineTo(112, 83 + up)
          ..lineTo(125, 96 + up),
        _stroke(_tint(.62), 7));
    _c.drawCircle(const Offset(166, 136), 29, _fill(_card));
    _c.drawCircle(const Offset(166, 136), 29, _stroke(_line, 2));
    _padlock(const Offset(166, 134), .56);
  }

  void _nfc() {
    void device(double x, double turn, bool code) {
      _c.save();
      _c.translate(x, 106);
      _c.rotate(turn);
      _phone(-29, -52);
      if (code) {
        _bar(-17, -20, 34);
        _bar(-17, -6, 26, _ink, 8);
        _bar(-17, 10, 30);
      } else {
        _ring(const Offset(0, -2), 14, 5);
      }
      _c.restore();
    }

    device(70 - 8 * (1 - t), .16, true);
    device(170 + 8 * (1 - t), -.16, false);
    _waves(const Offset(120, 74), -pi / 2, from: 9, step: 12);
    _c.drawCircle(const Offset(120, 74), 4.5, _fill(_ink));
  }

  void _nearby() {
    const at = Offset(120, 100);
    for (final (r, a) in const [(82.0, .16), (59.0, .30), (36.0, .50)]) {
      _c.drawCircle(at, r * (.7 + .3 * t), _stroke(_ink.withValues(alpha: a * t), 3));
    }
    _phone(98, 62, w: 44, h: 78);
    _padlock(const Offset(120, 98), .42);
    void spot(double x, double y, double w, double h) {
      _panel(_box(x - w / 2, y - h / 2, w, h, 8));
      _bar(x - w / 2 + 7, y - 7, w - 14, _soft, 5);
      _bar(x - w / 2 + 7, y + 3, w - 20, _ink, 5);
    }

    spot(49, 66, 46, 32);
    spot(192, 78, 30, 48);
    spot(176, 150, 48, 30);
  }

  void _done() {
    const at = Offset(120, 100);
    _ring(at, 70, 9, part: 1);
    final shield = _shield(at.translate(0, 1), 1.0);
    _c.drawPath(shield, _shade(shield.getBounds()));
    _c.save();
    _c.translate(120, 99);
    _tick(_stroke(colors.onPrimary, 9), 2.1);
    _c.restore();
    _sparkle(const Offset(196, 52), 9 * t);
    _sparkle(const Offset(46, 60), 6 * t);
  }

  void _sparkle(Offset at, double r) => _c.drawPath(
      Path()
        ..moveTo(at.dx, at.dy - r)
        ..quadraticBezierTo(at.dx, at.dy, at.dx + r, at.dy)
        ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy + r)
        ..quadraticBezierTo(at.dx, at.dy, at.dx - r, at.dy)
        ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy - r)
        ..close(),
      _fill(_ink));

  void _dashed(Path path, Paint pen) {
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 13) {
        _c.drawPath(m.extractPath(d, d + 6.5), pen);
      }
    }
  }
}
