import 'package:design/components.dart';
import 'package:design/places/place_colors.dart';
import 'package:design/theme.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// Words are written on a postcard's sky, over the place: they read on it
/// as on a card, by day and at dusk, light and dark (4.5:1).
void main() {
  tearDown(() => Shade.dark = false);

  /// The lowest the words go: how far the rate moved, on the wide one over
  /// a currency's line.
  const lowest = 0.55;

  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';
    test('words and figures read on the sky, $theme', () {
      Shade.dark = dark;
      for (final (name, colors) in [
        ('plain', SceneColors.plain),
        ('chosen', SceneColors.chosen),
      ]) {
        for (final down in const [0.1, 0.3, lowest]) {
          final under = colors.sky(down);
          for (final (what, ink) in <(String, Color)>[
            ('words', colors.words),
            ('figures', colors.figures),
          ]) {
            expect(
              contrastOf(Color.alphaBlend(ink, under), under),
              greaterThanOrEqualTo(4.5),
              reason: '$what, $name, $down down',
            );
          }
        }
      }
    });

    test('so does how far a rate moved, on the plain sky, $theme', () {
      Shade.dark = dark;
      for (final change in const [1, -1, 0]) {
        final under = SceneColors.plain.sky(lowest);
        expect(
          contrastOf(AppColors.ofMarket(change), under),
          greaterThanOrEqualTo(4.5),
          reason: 'moved $change',
        );
      }
    });

    test('the place stands out from its sky, the nearer the more, '
        '$theme', () {
      Shade.dark = dark;
      for (final colors in [SceneColors.plain, SceneColors.chosen]) {
        double off(Color c) => contrastOf(c, colors.below);
        expect(off(colors.mid), greaterThan(off(colors.far)));
        expect(off(colors.near), greaterThan(off(colors.mid)));
        expect(off(colors.near), greaterThan(2.9));
      }
    });
  }
}
