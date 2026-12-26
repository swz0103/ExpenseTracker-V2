import 'package:design/places/scene_art_europe.dart';
import 'package:design/places/scene_brush.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drawn.dart';
import '../support/scenes.dart';

/// The postcards of Europe: each place stands at the foot, and leaves the
/// sky to what is written on it.
void main() {
  test('each stands on the ground and leaves the words their sky', () async {
    expect(europeScenes, hasLength(9));
    final sky = await card('none');
    final wide = await head('none');
    for (final code in europeScenes.keys) {
      cardLeavesTheWords(await card(code), sky, code);
      headLeavesTheWords(await head(code), wide, code);
    }
  });

  test('each has the one warm light in it', () async {
    for (final code in europeScenes.keys) {
      expect(litIn(await card(code)), greaterThan(20), reason: code);
      expect(litIn(await head(code)), greaterThan(100), reason: code);
    }
  });

  test('the one with a mountain has snow on it', () async {
    final scene = await head('CHF');
    expect(
      [for (var y = 0; y < scene.height; y++) ...scene.row(y)]
          .where((c) => near(c, SceneBrush.snow))
          .length,
      greaterThan(100),
    );
  });
}
