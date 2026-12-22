import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme.dart';
import 'tones.dart';

// Tints, deeper words and colours picked from a name.

/// The flat tint of a card in [color], [amount] of it on the paper. On
/// the dark theme every hue as light and as coloured as the next
/// ([toneOf]): as light as a grey card ([AppColors.surface]) however weak
/// the tint, so a card shows on a page and on a sheet alike, and stronger
/// tints only a little lighter, so nothing glows.
Color tintOf(Color color, [double amount = 0.2]) {
  if (!Shade.dark) return Color.lerp(AppColors.paper, color, amount)!;
  final more = math.max(amount - 0.2, 0.0);
  return toneOf(
    color,
    light: 0.378 + more * 0.12,
    most: 0.03 * math.min(amount / 0.2, 1.0) + more * 0.1,
  );
}

/// The empty part of a bar or a ring in [color]: [amount] of it on the
/// paper; on the dark theme a groove, darker than the card it is let into.
Color trackOf(Color color, double amount) => Shade.dark
    ? toneOf(color, light: 0.325, most: 0.02)
    : tintOf(color, amount);

/// [color] a step deeper for words on its own tint, as little as reads at
/// 4.5:1 on a tint of up to 0.3; on the dark theme lighter, and as light
/// in every hue.
Color deepOf(Color color) {
  final under = tintOf(color, 0.3);
  if (Shade.dark) {
    for (var light = 0.79; light < 1; light += 0.01) {
      final words = toneOf(color, light: light, most: 0.085);
      if (contrastOf(words, under) >= 4.5) return words;
    }
    return const Color(0xFFFFFFFF);
  }
  for (var amount = 0.3; amount < 1; amount += 0.05) {
    final words = Color.lerp(color, _darkWords, amount)!;
    if (contrastOf(words, under) >= 4.5) return words;
  }
  return _darkWords;
}

/// Words on a solid [fill]: white where white reads at 4.5:1, otherwise
/// whichever of white and near black reads better, as near black does on
/// the accent in the dark theme. On a mid-tone neither reaches 4.5, and
/// the better ink is taken, never the worse (review 65 #4).
Color wordsOn(Color fill) {
  const white = Color(0xFFFFFFFF);
  const dark = Color(0xFF0F1A1F);
  final onWhite = contrastOf(white, fill);
  if (onWhite >= 4.5) return white;
  return contrastOf(dark, fill) >= onWhite ? dark : white;
}

/// A glyph on a solid [fill]: white where white reads at 3:1, as much
/// as a mark needs (WCAG 1.4.11), otherwise whichever of white and near
/// black reads better: near black on gold, olive and orange.
Color marksOn(Color fill) {
  const white = Color(0xFFFFFFFF);
  const dark = Color(0xFF0F1A1F);
  final onWhite = contrastOf(white, fill);
  if (onWhite >= 3) return white;
  return contrastOf(dark, fill) >= onWhite ? dark : white;
}

const _darkWords = Color(0xFF1A2228);

/// How far apart [a] and [b] read, as WCAG counts it: 1 to 21.
double contrastOf(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
}

/// A colour picked from [name], the same each time: for what has no
/// colour of its own, such as a tag, a merchant, a person or a loan.
Color nameColor(String name) {
  var sum = 0;
  for (final unit in name.codeUnits) {
    sum = (sum * 31 + unit) & 0x7fffffff;
  }
  return nameColors[sum % nameColors.length];
}

/// The colours [nameColor] picks from, light and dark.
const nameColors = [
  Palette.orange,
  Palette.rose,
  Palette.green,
  Palette.gold,
  Palette.periwinkle,
  Palette.teal,
  Palette.violet,
  Palette.blue,
];

/// What is filled with [color] itself: the page's own action, the chosen
/// one of a row, a switch that is on. The colour on the light theme; on
/// the dark one its hue at a middle lightness, the same for every colour,
/// so [chosenInk] reads on it and nothing glares.
Color chosenFill(Color color) =>
    Shade.dark ? toneOf(color, light: 0.52, most: 0.085) : color;

/// Words and marks on a [chosenFill].
Color chosenInk(Color color) => Shade.dark ? _onFill : wordsOn(color);

/// A glyph on a [chosenFill]: as [marksOn], white wherever it reads.
Color chosenMark(Color color) => Shade.dark ? _onFill : marksOn(color);

const _onFill = Color(0xFFEEF3F5);
