import 'package:design/places/flag_art.dart';
import 'package:design/places/flag_mark.dart';
import 'package:design/places/place_colors.dart';
import 'package:design/theme.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drawn.dart';

void main() {
  tearDown(() => Shade.dark = false);

  const side = 60;
  Future<Drawn> flag(String code) => drawn(
    side,
    side,
    (canvas) => FlagPainter(code).paint(canvas, const Size.square(60)),
  );

  test('every flag covers its square, and no two are alike', () async {
    final flags = {for (final code in flagArt.keys) code: await flag(code)};
    for (final MapEntry(key: code, value: one) in flags.entries) {
      expect(one.solid, isTrue, reason: code);
      for (final MapEntry(key: other, value: two) in flags.entries) {
        if (code.compareTo(other) >= 0) continue;
        expect(one.apartFrom(two), greaterThan(0.02), reason: '$code, $other');
      }
    }
  });

  test('those alike but for their order are the right way up', () async {
    const red = FlagColors.red;
    const white = FlagColors.white;
    for (final (code, above, below) in const [
      ('IDR', red, white),
      ('PLN', white, red),
      ('CZK', white, red),
    ]) {
      final drawn = await flag(code);
      expect(near(drawn.at(0.8, 0.2), above), isTrue, reason: '$code above');
      expect(near(drawn.at(0.8, 0.8), below), isTrue, reason: '$code below');
    }
    final japan = await flag('JPY');
    expect(near(japan.at(0.5, 0.5), red), isTrue);
    expect(near(japan.at(0.1, 0.1), white), isTrue);
  });

  test('on the dark theme each is the same flag, dimmer', () async {
    double light(Drawn of) => [
      for (var y = 0; y < side; y++)
        for (final color in of.row(y)) color.computeLuminance(),
    ].reduce((a, b) => a + b);
    for (final code in flagArt.keys) {
      Shade.dark = false;
      final day = await flag(code);
      Shade.dark = true;
      final night = await flag(code);
      expect(light(night), lessThan(light(day)), reason: code);
    }
  });
}
