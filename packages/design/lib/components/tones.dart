import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../theme.dart';
import 'colours.dart';

/// The dark theme's colours are of three kinds, each as light and as
/// coloured in every hue (2026-12-22), so they differ in hue alone.
enum Tone {
  /// A card's ground ([tintOf]).
  card(light: 0.365, most: 0.03),

  /// What is filled: a button, an icon's square, a chart's bars and lines
  /// ([solidFill], [markOf]), what is chosen among others. [solidInk]
  /// reads on it at 4.5:1.
  solid(light: 0.51, most: 0.085),

  /// What is written or drawn thin: words, icons. As dim as reads at
  /// 4.5:1 on every card.
  words(light: 0.75, most: 0.07);

  const Tone({required this.light, required this.most});

  /// How light, 0 to 1 as the eye sees it, and how much colour, in OKLCH.
  final double light;
  final double most;

  Color of(Color color) => toneOf(color, light: light, most: most);
}

/// [color]'s hue at the lightness [light] and with [most] of colour in
/// it, less only for one that is itself nearly grey, as 關於's slate is.
///
/// Worked out in OKLCH, where the same numbers look equally light and
/// equally coloured in every hue. Mixed into the dark paper, or made
/// equally bright in HSL, as before 2026-12-22, orange and brick came out
/// a muddy grey card and a pale pink bar beside greens and blues that
/// kept their colour.
Color toneOf(Color color, {required double light, required double most}) {
  final (chroma, hue) = _hueOf(color);
  return _color(light, most * math.min(chroma / _coloured, 1), hue);
}

/// From this much colour up, a colour is no grey.
const _coloured = 0.065;

/// How much colour [color] has, and its hue in radians: of its light
/// value when it has two, the colour it was chosen as.
(double, double) _hueOf(Color color) {
  final from = color is Shade ? Color(color.light) : color;
  final (r, g, b) = (_linear(from.r), _linear(from.g), _linear(from.b));
  final l = _root(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = _root(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = _root(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  final a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
  final c = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
  return (math.sqrt(a * a + c * c), math.atan2(c, a));
}

Color _color(double light, double chroma, double hue) {
  final (a, b) = (chroma * math.cos(hue), chroma * math.sin(hue));
  final l = _cube(light + 0.3963377774 * a + 0.2158037573 * b);
  final m = _cube(light - 0.1055613458 * a - 0.0638541728 * b);
  final s = _cube(light - 0.0894841775 * a - 1.2914855480 * b);
  return Color.from(
    alpha: 1,
    red: _shown(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
    green: _shown(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
    blue: _shown(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s),
  );
}

double _root(double x) => math.pow(x, 1 / 3).toDouble();
double _cube(double x) => x * x * x;

/// sRGB to light and back.
double _linear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
double _shown(double c) =>
    (c <= 0.0031308 ? 12.92 * c : 1.055 * math.pow(c, 1 / 2.4) - 0.055).clamp(
      0.0,
      1.0,
    );
