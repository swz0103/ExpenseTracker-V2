import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:design/glyphs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The glyphs drawn alike on purpose, each with the one before it.
const _alike = {
  // 其他 and 更多: three dots either way.
  Glyph.more: Glyph.other,
};

/// TST-02: every glyph the app shows is drawn, inside its square, and
/// none is drawn like another (a case copied and left unchanged) but
/// those of [_alike].
void main() {
  const side = 48;

  Future<Uint8List> draw(Glyph glyph, {bool tinted = true}) async {
    final recorder = ui.PictureRecorder();
    GlyphPainter(
      glyph,
      const Color(0xFF000000),
      1.6,
      tinted: tinted,
    ).paint(Canvas(recorder), const Size(side + 0.0, side + 0.0));
    final image = await recorder.endRecording().toImage(side, side);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  int inked(Uint8List rgba) {
    var n = 0;
    for (var i = 3; i < rgba.length; i += 4) {
      if (rgba[i] > 0) n++;
    }
    return n;
  }

  testWidgets('each glyph draws something, and no two draw alike', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final seen = <String, Glyph>{};
      for (final glyph in Glyph.values) {
        final rgba = await draw(glyph);
        final n = inked(rgba);
        expect(n, greaterThan(side), reason: '$glyph draws nearly nothing');
        expect(
          n,
          lessThan(side * side),
          reason: '$glyph fills its whole square',
        );
        final key = String.fromCharCodes(rgba);
        expect(
          seen[key],
          _alike[glyph],
          reason: '$glyph draws as ${seen[key]}',
        );
        seen[key] = glyph;
        // Untinted, only the strokes and dots: never more ink.
        expect(inked(await draw(glyph, tinted: false)), lessThanOrEqualTo(n));
      }
    });
  });

  testWidgets('a glyph keeps its size, centred, when given more room', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 100,
            height: 100,
            child: GlyphIcon(Glyph.home, size: 30),
          ),
        ),
      ),
    );
    final box = find.byType(CustomPaint).last;
    expect(tester.getSize(box), const Size(30, 30));
    expect(tester.getCenter(box), const Offset(400, 300));
    const painter = GlyphPainter(Glyph.home, Color(0xFF000000), 1.6);
    expect(painter.shouldRepaint(painter), isFalse);
    expect(
      painter.shouldRepaint(
        const GlyphPainter(Glyph.food, Color(0xFF000000), 1.6),
      ),
      isTrue,
    );
  });
}
