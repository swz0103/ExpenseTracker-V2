import 'dart:math' as math;

import 'package:design/components.dart';
import 'package:design/theme.dart';
import 'package:design/widget_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The dark theme's colours as one set (2026-12-22): cards, solid fills
/// and words each differ in hue alone, a chart's bars are what buttons are
/// filled with, the greys are four clear steps, all that is chosen is
/// filled alike, what can be pressed is lighter than what it lies on, and
/// words, no brighter than they need be, read on every one of them.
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
    ('solid fill', solidFill),
    ('mark', markOf),
    ('word', deepOf),
    ('colour itself', _itself),
  ]) {
    test('a $name is as light in every hue', () {
      final lights = [for (final c in hues.values) _look(make(c)).light];
      expect(
        lights.reduce(math.max) - lights.reduce(math.min),
        lessThan(0.01),
        reason: '$lights',
      );
    });

    test('a $name is as coloured in every hue', () {
      final chromas = [for (final c in hues.values) _look(make(c)).chroma];
      // But for slate, all but grey, and the two browns beside it.
      chromas.sort();
      final most = chromas.last;
      expect(chromas.where((c) => c < most * 0.7).length, lessThanOrEqualTo(1));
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
      final solid = contrastOf(solidInk(color), solidFill(color));
      final tint = contrastOf(deepOf(color), tintOf(color, 0.3));
      return solid >= 4.5 && tint >= 4.5 ? null : 'fill $solid, tint $tint';
    });
  });

  test('words read at 4.5:1 on a stronger tint, told how strong', () {
    everyHue((color) {
      final read = contrastOf(deepOf(color, 0.4), tintOf(color, 0.4));
      return read >= 4.5 ? null : 'words $read';
    });
  });

  test('a loss, a gain or the accent reads at 4.5:1 on a card of any '
      'colour, and keeps its own colour where that does', () {
    const said = [AppColors.negative, AppColors.positive, AppColors.accent];
    everyHue((color) {
      final ground = tintOf(color);
      for (final words in said) {
        final shown = wordsOver(ground, words);
        final read = contrastOf(shown, ground);
        if (read < 4.5) return '$words reads at $read';
        if (contrastOf(words, ground) >= 4.5 && shown != words) {
          return '$words changed for nothing';
        }
      }
      return null;
    });
    for (final words in said) {
      expect(wordsOver(AppColors.paper, words), words);
    }
  });

  test('a small mark shows on a card of its own colour and on the page, its '
      'words reading at 4.5:1', () {
    everyHue((color) {
      final (:ground, :words) = badgeOf(color);
      final card = contrastOf(ground, tintOf(color, 0.3));
      final page = contrastOf(ground, AppColors.paper);
      final read = contrastOf(words, ground);
      return card > 1.2 && page > 1.35 && read >= 4.5
          ? null
          : 'card $card, page $page, words $read';
    });
  });

  test('a bar is as deep as a button, income\'s as spending\'s', () {
    everyHue(
      (color) => markOf(color) == solidFill(color) ? null : 'not a button\'s',
    );
  });

  test('what is chosen is filled as a button is, its words in one ink', () {
    everyHue((color) {
      final fill = pickedFill(color, picked: true, rest: AppColors.surface);
      final ink = pickedInk(color, picked: true, rest: AppColors.muted);
      return fill == solidFill(color) && ink == solidInk(color)
          ? null
          : 'filled $fill, written $ink';
    });
    expect(
      pickedFill(AppColors.accent, picked: false, rest: AppColors.surface),
      AppColors.surface,
    );
    Shade.dark = false;
    expect(
      pickedFill(AppColors.accent, picked: true, rest: AppColors.surface),
      AppColors.surface,
    );
  });

  test('what can be pressed is a step lighter than what it lies on', () {
    const onPages = [
      PressColors.button,
      PressColors.choice,
      PressColors.pill,
      PressColors.figure,
      PressColors.padKey,
    ];
    for (final ground in [AppColors.paper, AppColors.panel, PressColors.pad]) {
      for (final button in onPages) {
        expect(contrastOf(button, ground), greaterThan(1.35));
      }
    }
    expect(contrastOf(PressColors.padSide, PressColors.pad), greaterThan(1.35));
    everyHue((color) {
      final card = tintOf(color, 0.3);
      final button = Color.alphaBlend(PressColors.raised, card);
      final step = contrastOf(button, card);
      return button.computeLuminance() > card.computeLuminance() && step > 1.2
          ? null
          : 'a step of $step';
    });
  });

  test('ink reads at 4.5:1 on what can be pressed, on any card', () {
    for (final ink in [
      AppColors.ink,
      PressColors.quiet,
      PressColors.accent,
      pressInk(AppColors.negative),
    ]) {
      expect(contrastOf(ink, PressColors.button), greaterThanOrEqualTo(4.5));
      everyHue((color) {
        final on = contrastOf(
          ink,
          Color.alphaBlend(PressColors.raised, tintOf(color, 0.3)),
        );
        return on >= 4.5 ? null : '$on';
      });
    }
  });

  test('words are no brighter than they need be, and in the same order', () {
    final [ink, muted, hint, faint] = [
      for (final c in [
        AppColors.ink,
        AppColors.muted,
        AppColors.hint,
        AppColors.faint,
      ])
        _look(c).light,
    ];
    expect(ink, inInclusiveRange(0.79, 0.82));
    expect(muted, inInclusiveRange(0.74, 0.76));
    expect([ink > muted, muted > hint, hint > faint], everyElement(isTrue));
    everyHue((color) {
      final words = _look(deepOf(color)).light;
      return words <= 0.76 ? null : '$words';
    });
    for (final ground in [
      AppColors.paper,
      AppColors.panel,
      AppColors.surface,
      AppColors.hero,
      AppColors.selected,
    ]) {
      for (final words in [AppColors.ink, AppColors.muted, AppColors.hint]) {
        expect(contrastOf(words, ground), greaterThanOrEqualTo(4.5));
      }
    }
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
    expect(AppColors.field.darkValue, AppColors.surface.darkValue);
    expect(AppColors.dialog.darkValue, AppColors.panel.darkValue);
    expect(AppColors.track.darkValue, AppColors.white.darkValue);
  });

  test('the home-screen widget has the app\'s own dark tones', () {
    expect(WidgetColors.card.darkValue, AppColors.white.darkValue);
    expect(WidgetColors.track.darkValue, AppColors.paper.darkValue);
    expect(WidgetColors.accent.darkValue, AppColors.accent.darkValue);
    expect(WidgetColors.expense.darkValue, AppColors.negative.darkValue);
    for (final (button, color) in [
      (WidgetColors.fill, AppColors.accent),
      (WidgetColors.expenseButton, AppColors.negative),
      (WidgetColors.incomeButton, AppColors.positive),
    ]) {
      expect(button.darkValue, solidFill(color).toARGB32());
    }
    expect(
      WidgetColors.onButton.darkValue,
      solidInk(AppColors.negative).toARGB32(),
    );
  });

  test('the home-screen widget\'s words read in both themes', () {
    double light(int value) => Color(value).computeLuminance();
    double contrast(int a, int b) {
      final (x, y) = (light(a), light(b));
      return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
    }

    for (final of in <int Function(Shade)>[
      (shade) => shade.light,
      (shade) => shade.darkValue,
    ]) {
      for (final (words, on) in const [
        (WidgetColors.ink, WidgetColors.card),
        (WidgetColors.ink, WidgetColors.tile),
        (WidgetColors.muted, WidgetColors.card),
        (WidgetColors.near, WidgetColors.card),
        (WidgetColors.accent, WidgetColors.card),
        (WidgetColors.expense, WidgetColors.card),
      ]) {
        expect(
          contrast(of(words), of(on)),
          greaterThanOrEqualTo(4.5),
          reason: '$words on $on',
        );
      }
    }
  });

  test('the light theme fills with the colour itself', () {
    Shade.dark = false;
    everyHue(
      (color) => solidFill(color) == color ? null : 'not its own colour',
    );
  });
}

Color _itself(Color color) => Color((color as Shade).darkValue);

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
