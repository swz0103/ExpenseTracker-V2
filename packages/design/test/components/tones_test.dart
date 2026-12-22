import 'dart:math' as math;

import 'package:design/components.dart';
import 'package:design/theme.dart';
import 'package:design/widget_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The dark theme's colours as one set (2026-12-22): coloured cards and
/// solid fills differ in hue alone, the greys are four clear steps, and
/// words read on every one of them.
void main() {
  setUp(() => Shade.dark = true);
  tearDown(() => Shade.dark = false);

  final hues = <String, Shade>{
    ...Palette.all,
    for (final (i, s) in AppColors.shades.indexed) 'shade $i': s,
    'cash': AppColors.cash,
    'bank': AppColors.bank,
    'wallet': AppColors.wallet,
    'card': AppColors.card,
    'holdings': AppColors.holdings,
    'receivable': AppColors.receivable,
    'negative': AppColors.negative,
    'positive': AppColors.positive,
    'accent': AppColors.accent,
  };

  /// What is wrong with [of] in any hue, one line each.
  void everyHue(String? Function(Shade color) of) {
    final faults = [
      for (final MapEntry(key: name, value: color) in hues.entries)
        if (of(color) case final fault?) '$name: $fault',
    ];
    expect(faults, isEmpty, reason: faults.join('\n'));
  }

  for (final (name, make) in <(String, Color Function(Color))>[
    ('tint', tintOf),
    ('solid fill', chosenFill),
  ]) {
    test('a $name is as light in every hue', () {
      final lights = [for (final c in hues.values) _look(make(c)).light];
      expect(
        lights.reduce(math.max) - lights.reduce(math.min),
        lessThan(0.01),
        reason: '$lights',
      );
    });

    test('a $name keeps the hue its colour was chosen as', () {
      everyHue((color) {
        final was = _look(Color(color.light));
        final now = _look(make(color));
        if (was.chroma < 0.03) return null;
        final turned = (now.hue - was.hue + 540) % 360 - 180;
        return turned.abs() < 6 ? null : 'turned ${turned.round()}°';
      });
    });
  }

  test('words read at 4.5:1 on a solid fill, and in a colour on its tint', () {
    everyHue((color) {
      final solid = contrastOf(chosenInk(color), chosenFill(color));
      final tint = contrastOf(deepOf(color), tintOf(color, 0.3));
      return solid >= 4.5 && tint >= 4.5 ? null : 'fill $solid, tint $tint';
    });
  });

  test('a weak tint is as light as a grey card, not lost on a sheet', () {
    final card = _look(AppColors.surface).light;
    everyHue((color) {
      final weak = _look(tintOf(color, 0.1)).light;
      return (weak - card).abs() < 0.02 ? null : '$weak, a card $card';
    });
  });

  test('an empty track is darker than the card it is let into', () {
    everyHue(
      (color) => _look(trackOf(color, 0.3)).light < _look(tintOf(color)).light
          ? null
          : 'as light as its card',
    );
  });

  test('the greys are four, each a clear step lighter than the last', () {
    final steps = [
      AppColors.paper,
      AppColors.white,
      AppColors.surface,
      AppColors.line,
    ];
    for (var i = 1; i < steps.length; i++) {
      expect(
        _look(steps[i]).light - _look(steps[i - 1]).light,
        greaterThan(0.03),
      );
    }
    expect(AppColors.group.darkValue, AppColors.surface.darkValue);
    expect(AppColors.tile.darkValue, AppColors.surface.darkValue);
    expect(AppColors.button.darkValue, AppColors.surface.darkValue);
    expect(AppColors.dialog.darkValue, AppColors.panel.darkValue);
    expect(AppColors.track.darkValue, AppColors.line.darkValue);
  });

  test('the home-screen widget has the app\'s own dark tones', () {
    expect(WidgetColors.card.darkValue, AppColors.white.darkValue);
    expect(WidgetColors.track.darkValue, AppColors.track.darkValue);
    for (final (button, color) in [
      (WidgetColors.expenseButton, AppColors.negative),
      (WidgetColors.incomeButton, AppColors.positive),
    ]) {
      expect(button.darkValue, chosenFill(color).toARGB32());
    }
    expect(
      WidgetColors.onButton.darkValue,
      chosenInk(AppColors.negative).toARGB32(),
    );
  });

  test('the light theme fills with the colour itself', () {
    Shade.dark = false;
    everyHue(
      (color) => chosenFill(color) == color ? null : 'not its own colour',
    );
  });
}

/// How light [color] is (0 to 1), how much colour it has and its hue in
/// degrees, in OKLCH; worked out here apart from the code under test.
({double light, double chroma, double hue}) _look(Color color) {
  double lin(double v) =>
      v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  double root(double v) => math.pow(v, 1 / 3).toDouble();
  final (r, g, b) = (lin(color.r), lin(color.g), lin(color.b));
  final l = root(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = root(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = root(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  final x = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
  final y = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
  return (
    light: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    chroma: math.sqrt(x * x + y * y),
    hue: math.atan2(y, x) * 180 / math.pi,
  );
}
