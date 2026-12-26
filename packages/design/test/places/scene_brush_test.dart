import 'package:design/places/place_colors.dart';
import 'package:design/places/scene_brush.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drawn.dart';

void main() {
  const paper = Color(0xFFFFFFFF);
  const ink = Color(0xFF112233);

  /// What [draw] draws standing on the ground of a sheet 200 by 100.
  Future<Drawn> on(void Function(SceneBrush b) draw, {bool wide = false}) =>
      drawn(200, 100, (canvas) {
        canvas.drawPaint(Paint()..color = paper);
        draw(
          SceneBrush(
            canvas,
            width: 200,
            ground: 100,
            colors: SceneColors.plain,
            wide: wide,
          ),
        );
      });

  test('heights are from the ground up', () async {
    final block = await on((b) => b.block(20, 60, 40, ink));
    expect(block.pixel(40, 65), ink);
    expect(block.pixel(40, 99), ink);
    expect(block.pixel(40, 55), paper);
    expect(block.pixel(70, 80), paper);
    final shape = await on((b) => b.shape([(0, 0), (50, 50), (100, 0)], ink));
    expect(shape.pixel(50, 55), ink);
    expect(shape.pixel(20, 55), paper);
  });

  test('hills and water run down to the foot', () async {
    final hills = await on((b) => b.hills((0, 20), [(100, 60, 200, 20)], ink));
    for (final x in const [1, 100, 198]) {
      expect(hills.pixel(x, 98), ink);
    }
    expect(hills.pixel(100, 65), ink);
    expect(hills.pixel(5, 65), paper);
    final water = await on((b) => b.water(ink));
    expect(water.row(98), everyElement(ink));
    expect(water.row(80), everyElement(paper));
    final street = await on((b) => b.street(ink));
    expect(street.row(97), everyElement(ink));
    expect(street.row(90), everyElement(paper));
  });

  test('a skyline, a fir and a boat are in the colours of the place', () async {
    final far = await on((b) => b.skyline([(10, 30, 20), (50, 60, 20)]));
    expect(near(far.pixel(20, 80), SceneColors.plain.far), isTrue);
    expect(near(far.pixel(60, 50), SceneColors.plain.far), isTrue);
    expect(far.pixel(20, 50), paper);
    final fir = await on((b) => b.fir(100, 40));
    expect(near(fir.pixel(100, 80), SceneColors.plain.near), isTrue);
    expect(fir.pixel(130, 80), paper);
    final boat = await on((b) => b.boat(100, 12));
    expect(near(boat.pixel(100, 91), SceneColors.light), isTrue);
    expect(near(boat.pixel(104, 75), SceneColors.light), isTrue);
    final sun = await on((b) => b.sun(100, 60));
    expect(near(sun.pixel(100, 40), SceneColors.light), isTrue);
    expect(sun.pixel(100, 25), paper);
  });

  test('on a wide picture the sun is out of the words\' way', () async {
    void sun(SceneBrush b) => b.sun(30, 60, onWide: (150, 60));
    final card = await on(sun);
    expect(near(card.pixel(30, 40), SceneColors.light), isTrue);
    expect(card.pixel(150, 40), paper);
    final head = await on(sun, wide: true);
    expect(head.pixel(30, 40), paper);
    expect(near(head.pixel(150, 40), SceneColors.light), isTrue);
    // One with nowhere else to be stays.
    final same = await on((b) => b.sun(150, 60), wide: true);
    expect(near(same.pixel(150, 40), SceneColors.light), isTrue);
  });

  test('what is inside a mountain does not leave it', () async {
    final snow = await on((b) {
      final mountain = Path()
        ..addPolygon(const [
          Offset(50, 100),
          Offset(100, 20),
          Offset(150, 100),
        ], true);
      b.inside(mountain, () => b.block(0, 200, 90, ink));
      b.circle(10, 80, 4, ink);
    });
    expect(snow.pixel(100, 60), ink);
    expect(snow.pixel(60, 30), paper);
    expect(snow.pixel(10, 20), ink);
  });

  test('steps along a line are as far apart as asked', () async {
    late List<Offset> steps;
    await on((b) {
      final line = b.bent((0, 50), [(100, 50, 200, 50)]);
      b.along(line, 2, ink);
      steps = b.steps(line, 20).toList();
    });
    expect(steps, hasLength(10));
    expect(steps.first.dx, closeTo(2, 0.5));
    expect(steps[1].dx - steps[0].dx, closeTo(20, 0.5));
    expect(steps.map((s) => s.dy), everyElement(closeTo(50, 0.01)));
  });
}
