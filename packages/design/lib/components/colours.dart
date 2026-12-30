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
    light: Tone.card.light + more * 0.06,
    most: Tone.card.most * math.min(amount / 0.2, 1.0) + more * 0.1,
  );
}

/// The empty part of a bar or a ring in [color]: [amount] of it on the
/// paper; on the dark theme a groove, darker than the card it is let into.
Color trackOf(Color color, double amount) => Shade.dark
    ? toneOf(color, light: 0.325, most: 0.02)
    : tintOf(color, amount);

/// A bar beside a [markOf] one that stands for what was before, such as
/// 比較's last month: the same colour, quieter.
Color pastMarkOf(Color color) =>
    Shade.dark ? toneOf(color, light: 0.45, most: 0.045) : tintOf(color, 0.4);

/// [color] a step deeper for words on its own tint, as little as reads at
/// 4.5:1 on a tint of up to [tint]; on the dark theme lighter, and as light
/// in every hue.
Color deepOf(Color color, [double tint = 0.3]) =>
    _deepOn(tintOf(color, tint), color);

/// [color] for words on [ground]: itself where it reads at 4.5:1 there,
/// else [deepOf]'s way by as little as does, such as a loss in red on a
/// card tinted another colour.
Color wordsOver(Color ground, Color color) =>
    contrastOf(color, ground) >= 4.5 ? color : _deepOn(ground, color, 0.05);

/// The ground of a small mark in [color] such as `Pill`, and its words: a
/// strong tint; on the dark theme a step lighter and with more colour than
/// a card ([tintOf]), which every tint there is as light as, so the mark
/// shows on a card of its own colour as on the page.
({Color ground, Color words}) badgeOf(Color color) {
  final ground = Shade.dark
      ? toneOf(color, light: 0.43, most: 0.06)
      : tintOf(color, 0.3);
  return (ground: ground, words: _deepOn(ground, color));
}

/// [color] deeper, or on the dark theme lighter, by as little as reads at
/// 4.5:1 [under] it, and a little over: a painted colour is rounded.
/// [from] is how much deeper it is to begin with on the light theme.
Color _deepOn(Color under, Color color, [double from = 0.3]) {
  if (Shade.dark) {
    for (var light = Tone.words.light; light < 1; light += 0.01) {
      final words = toneOf(color, light: light, most: Tone.words.most);
      if (contrastOf(words, under) >= _reads) return words;
    }
    return const Color(0xFFFFFFFF);
  }
  for (var amount = from; amount < 1; amount += 0.05) {
    final words = Color.lerp(color, _darkWords, amount)!;
    if (contrastOf(words, under) >= _reads) return words;
  }
  return _darkWords;
}

const _reads = 4.55;

/// Words on a solid [fill]: white where white reads at 4.5:1, otherwise
/// whichever of white and near black reads better, as near black does on
/// the accent in the dark theme. On a mid-tone neither reaches 4.5, and
/// the better ink is taken, never the worse.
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

/// What is filled with [color] itself: the page's own action, a switch
/// that is on, an icon's square. The colour on the light theme; on the
/// dark one [Tone.solid] of it, so white reads on it and nothing glares.
Color solidFill(Color color) => Shade.dark ? Tone.solid.of(color) : color;

/// Words and marks on a [solidFill].
Color solidInk(Color color) => Shade.dark ? _onSolid : wordsOn(color);

/// A glyph on a [solidFill]: as [marksOn], white wherever it reads.
Color solidMark(Color color) => Shade.dark ? _onSolid : marksOn(color);

/// Not quite white, which glares on the dark theme.
const _onSolid = Color(0xFFE7ECEE);

/// The ground of one that may be [picked] among others, such as a day, an
/// account or a page's tab. On the dark theme every picked one looks the
/// same (2026-12-22): filled with [solidFill] of [color], with no outline,
/// everything written on it in one ink ([pickedInk]). Otherwise [rest],
/// which on the light theme is told whether it is picked by its caller.
Color pickedFill(Color color, {required bool picked, required Color rest}) =>
    picked && Shade.dark ? solidFill(color) : rest;

/// Words and marks on a [pickedFill]; [rest] unless it is picked on the
/// dark theme.
Color pickedInk(
  Color color, {
  required bool picked,
  Color rest = AppColors.ink,
}) => picked && Shade.dark ? solidInk(color) : rest;
