import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme.dart';

// Tints, deeper words and colours picked from a name.

/// [color] mixed into the paper: the flat tint of a card in that colour.
/// The same mix on the dark paper gives the dark card, as deep as an
/// account's card (a little under a fifth of the colour); stronger tints
/// grow much more slowly there, so nothing on the dark theme glows.
Color tintOf(Color color, [double amount = 0.2]) => Color.lerp(
  AppColors.paper,
  color,
  Shade.dark ? _darkAmount(amount) : amount,
)!;

double _darkAmount(double amount) =>
    amount <= 0.2 ? amount * 0.95 : 0.19 + (amount - 0.2) * 0.4;

/// [color] a step deeper for words on its own tint, or a step lighter on
/// the dark theme: as little as reads at 4.5:1 on a tint of up to 0.3.
Color deepOf(Color color) {
  final toward = Shade.dark ? const Color(0xFFFFFFFF) : _darkWords;
  final under = tintOf(color, 0.3);
  for (var amount = Shade.dark ? 0.2 : 0.3; amount < 1; amount += 0.05) {
    final words = Color.lerp(color, toward, amount)!;
    if (contrastOf(words, under) >= 4.5) return words;
  }
  return toward;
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

/// A chosen button's fill, among others of its kind: solid on the light
/// theme; on the dark one a quiet tint of it, outlined ([chosenEdge]) and
/// with words in its own hue ([chosenInk]), not a bright block.
Color chosenFill(Color color) => Shade.dark ? tintOf(color, 0.3) : color;

/// Words and marks on a chosen button.
Color chosenInk(Color color) => Shade.dark ? deepOf(color) : wordsOn(color);

/// The outline of a chosen button: only on the dark theme.
BorderSide chosenEdge(Color color) =>
    Shade.dark ? BorderSide(color: color, width: 1.5) : BorderSide.none;
