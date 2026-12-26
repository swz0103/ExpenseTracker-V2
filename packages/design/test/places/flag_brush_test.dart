import 'package:design/places/flag_brush.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drawn.dart';

void main() {
  const paper = Color(0xFFFFFFFF);
  const ink = Color(0xFF112233);
  const other = Color(0xFFCC3322);

  /// A square of paper with what [draw] draws on it.
  Future<Drawn> on(void Function(FlagBrush b) draw) =>
      drawn(100, 100, (canvas) {
        canvas.scale(100);
        final brush = FlagBrush(canvas)..ground(paper);
        draw(brush);
      });

  test('bands share the square, with no line of the page between', () async {
    final flat = await on((b) => b.bands(const [ink, other, ink]));
    expect(flat.at(0.5, 0.1), ink);
    expect(flat.at(0.5, 0.5), other);
    expect(flat.at(0.5, 0.9), ink);
    for (var y = 0; y < 100; y++) {
      expect(near(flat.pixel(50, y), paper), isFalse, reason: 'at $y');
    }
    final upright = await on(
      (b) => b.bands(const [ink, other, ink], upright: true),
    );
    expect(upright.at(0.1, 0.5), ink);
    expect(upright.at(0.5, 0.9), other);
  });

  test('a star has its first point up, unless turned', () async {
    const at = Offset(0.5, 0.5);
    final up = await on((b) => b.star(at, 0.4, ink));
    expect(up.at(0.5, 0.15), ink);
    expect(up.at(0.5, 0.87), paper);
    final down = await on((b) => b.star(at, 0.4, ink, turn: 3.14159));
    expect(down.at(0.5, 0.85), ink);
    expect(down.at(0.5, 0.13), paper);
  });

  test('a moon is open on the side its bite is moved to', () async {
    final moon = await on(
      (b) => b.moon(const Offset(0.5, 0.5), 0.4, ink, bite: 0.3, aside: 0.1),
    );
    expect(moon.at(0.13, 0.5), ink);
    expect(moon.at(0.6, 0.5), paper);
  });

  test(
    'a cross is as thick each way, and a wedge comes from the pole',
    () async {
      final cross = await on((b) => b.cross(0.3, 0.2, ink));
      expect(cross.at(0.4, 0.05), ink);
      expect(cross.at(0.95, 0.5), ink);
      expect(cross.at(0.95, 0.35), paper);
      expect(cross.at(0.1, 0.1), paper);
      final wedge = await on((b) => b.wedge(0.6, ink));
      expect(wedge.at(0.02, 0.5), ink);
      expect(wedge.at(0.55, 0.5), ink);
      expect(wedge.at(0.55, 0.3), paper);
    },
  );

  test('the British flag stays in its box', () async {
    final corner = await on(
      (b) => b.unionJack(const Rect.fromLTWH(0, 0, 0.5, 0.5), 0.5),
    );
    expect(near(corner.at(0.25, 0.25), paper), isFalse);
    expect(corner.at(0.75, 0.25), paper);
    expect(corner.at(0.25, 0.75), paper);
    expect(corner.at(0.52, 0.52), paper);
  });

  test('what is turned leaves the rest as it was', () async {
    final turned = await on(
      (b) => b
        ..turned(
          const Offset(0.5, 0.5),
          3.14159 / 2,
          () => b.bar(0, -0.05, 0.4, 0.1, ink),
        )
        ..circle(const Offset(0.1, 0.1), 0.05, other)
        ..line(const Offset(0.8, 0), const Offset(0.8, 1), 0.06, other),
    );
    expect(turned.at(0.5, 0.8), ink);
    expect(turned.at(0.8, 0.5), other);
    expect(turned.at(0.7, 0.5), paper);
    expect(turned.at(0.1, 0.1), other);
  });
}
