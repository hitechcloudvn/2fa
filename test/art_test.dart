import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/src/data/settings.dart';
import 'package:hitechcloud_2fa/src/ui/art.dart';
import 'package:hitechcloud_2fa/src/ui/theme.dart';

void main() {
  // Xem bằng mắt: ANH=/thư/mục flutter test test/art_test.dart
  testWidgets('hình minh hoạ: hình nào cũng vẽ được, khác nhau, và đổi theo sáng tối', (tester) async {
    final out = Platform.environment['ANH'];
    final seen = <int>{};
    await tester.runAsync(() async {
      for (final b in Brightness.values) {
        final colors = buildTheme(b).colorScheme;
        for (final kind in ArtKind.values) {
          final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
          canvas.drawRect(const Rect.fromLTWH(0, 0, 960, 800), Paint()..color = colors.surface);
          ArtPainter(kind, colors).paint(canvas, const Size(960, 800));
          final image = await recorder.endRecording().toImage(960, 800);
          final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
          seen.add(Object.hashAll(bytes));
          if (out != null) File('$out/${kind.name}-${b == Brightness.light ? 'sang' : 'toi'}.png').writeAsBytesSync(bytes);
        }
      }
    });
    expect(seen, hasLength(ArtKind.values.length * 2));
  });

  testWidgets('hình minh hoạ: tắt hiệu ứng thì đứng yên ngay, trình đọc màn hình bỏ qua', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light, accent: Accent.jade),
      home: const MediaQuery(data: MediaQueryData(disableAnimations: true), child: Center(child: Art(ArtKind.empty, size: 120))),
    ));
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.getSize(find.byType(CustomPaint).last), const Size(120, 100));
    expect(find.semantics.byLabel(RegExp('.')), findsNothing);
    semantics.dispose();
  });
}
