import 'package:design/places/scene_brush.dart';
import 'package:design/places/scene_view.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'drawn.dart';

/// The postcard of [code] as 匯率 draws it on a card.
Future<Drawn> card(String code, {bool chosen = false}) =>
    _scene(code, 110, 86, chosen: chosen, wide: false);

/// The one over a currency's line, as wide as the page.
Future<Drawn> head(String code) =>
    _scene(code, 320, 148, chosen: false, wide: true);

Future<Drawn> _scene(
  String code,
  int width,
  int height, {
  required bool chosen,
  required bool wide,
}) => drawn(
  width,
  height,
  (canvas) => ScenePainter(
    code,
    chosen: chosen,
    wide: wide,
  ).paint(canvas, Size(width.toDouble(), height.toDouble())),
);

/// The highest row with more in it than the sky, in the columns [from] to
/// [to]; the picture's height for none.
int topOf(Drawn scene, Drawn sky, {int from = 0, int? to}) {
  for (var y = 0; y < scene.height; y++) {
    for (var x = from; x < (to ?? scene.width); x++) {
      if (!near(scene.pixel(x, y), sky.pixel(x, y))) return y;
    }
  }
  return scene.height;
}

/// Checks that a [card]'s scene stands on the ground and leaves its [sky]
/// clear where words are: the name across it, and the figure at its left;
/// a spire may stand between the two at the right.
void cardLeavesTheWords(Drawn scene, Drawn sky, String reason) {
  expect(topOf(scene, sky), greaterThan(24), reason: reason);
  expect(topOf(scene, sky, to: 50), greaterThanOrEqualTo(40), reason: reason);
  _standsOnTheGround(scene, sky, reason);
}

/// Checks that a [head]'s scene does: nothing by the words at its left is
/// higher than [SceneBrush.clear], nor by the figure, which is wider.
void headLeavesTheWords(Drawn scene, Drawn sky, String reason) {
  const zoom = 320 / 230;
  final clear = SceneBrush.clear;
  expect(
    topOf(scene, sky, to: (clear.across * zoom).floor()),
    greaterThanOrEqualTo((scene.height - clear.high * zoom).floor()),
    reason: '$reason, by the words',
  );
  expect(
    topOf(scene, sky, to: 128),
    greaterThanOrEqualTo(68),
    reason: '$reason, by the figure',
  );
  _standsOnTheGround(scene, sky, reason);
}

void _standsOnTheGround(Drawn scene, Drawn sky, String reason) {
  final foot = scene.height - 1;
  expect(
    [
      for (final (x, color) in scene.row(foot).indexed)
        if (near(color, sky.pixel(x, foot))) x,
    ],
    isEmpty,
    reason: '$reason, at its foot',
  );
}

/// How many points of [scene] are in the warm light.
int litIn(Drawn scene) =>
    [for (var y = 0; y < scene.height; y++) ...scene.row(y)]
        .where((c) => near(c, SceneColors.light))
        .length;
