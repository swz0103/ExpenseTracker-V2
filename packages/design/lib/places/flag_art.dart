import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'flag_brush.dart';
import 'place_colors.dart';

const _red = FlagColors.red;
const _blue = FlagColors.blue;
const _gold = FlagColors.gold;
const _white = FlagColors.white;
const _green = FlagColors.green;

/// How the flag of each currency's country is drawn, by its code.
final flagArt = <String, void Function(FlagBrush b)>{
  'JPY': (b) => b
    ..ground(_white)
    ..circle(const Offset(0.5, 0.5), 0.27, _red),
  'KRW': _korea,
  'CNY': _china,
  'HKD': _hongKong,
  'MOP': _macau,
  'THB': (b) => b
    ..ground(_red)
    ..bar(0, 1 / 6, 1, 4 / 6, _white)
    ..bar(0, 2 / 6, 1, 2 / 6, _blue),
  'VND': (b) => b
    ..ground(_red)
    ..star(const Offset(0.5, 0.52), 0.30, _gold),
  'SGD': _singapore,
  'MYR': _malaysia,
  'IDR': (b) => b.bands(const [_red, _white]),
  'PHP': (b) => b
    ..bands(const [_blue, _red])
    ..wedge(0.62, _white)
    ..star(const Offset(0.24, 0.5), 0.13, _gold, points: 8, inner: 0.6),
  'INR': _india,
  'EUR': (b) {
    b.ground(_blue);
    for (var i = 0; i < 12; i++) {
      final at = Offset.fromDirection(i * math.pi / 6, 0.30);
      b.star(const Offset(0.5, 0.5) + at, 0.062, _gold);
    }
  },
  'GBP': (b) => b.unionJack(const Rect.fromLTWH(-0.15, 0, 1.3, 1), 0.82),
  'CHF': (b) => b
    ..ground(_red)
    ..bar(0.42, 0.24, 0.16, 0.52, _white)
    ..bar(0.24, 0.42, 0.52, 0.16, _white),
  'CZK': (b) => b
    ..bands(const [_white, _red])
    ..wedge(0.55, _blue),
  'SEK': (b) => b
    ..ground(_blue)
    ..cross(0.32, 0.16, _gold),
  'NOK': (b) => b
    ..ground(_red)
    ..cross(0.29, 0.22, _white)
    ..cross(0.345, 0.11, _blue),
  'DKK': (b) => b
    ..ground(_red)
    ..cross(0.32, 0.15, _white),
  'PLN': (b) => b.bands(const [_white, _red]),
  'TRY': (b) => b
    ..ground(_red)
    ..moon(const Offset(0.42, 0.5), 0.22, _white, bite: 0.175, aside: 0.06)
    ..star(const Offset(0.68, 0.5), 0.10, _white, turn: 0.3),
  'USD': _america,
  'CAD': _canada,
  'MXN': (b) => b
    ..bands(const [_green, _white, _red], upright: true)
    ..circle(const Offset(0.5, 0.5), 0.09, FlagColors.brown),
  'AUD': (b) {
    _southern(b);
    b.star(const Offset(0.32, 0.72), 0.11, _white, points: 7, inner: 0.45);
    for (final (x, y, r) in const [
      (0.74, 0.24, 0.055),
      (0.62, 0.46, 0.055),
      (0.87, 0.42, 0.05),
      (0.74, 0.74, 0.055),
      (0.80, 0.54, 0.03),
    ]) {
      b.star(Offset(x, y), r, _white, points: 7, inner: 0.45);
    }
  },
  'NZD': (b) {
    _southern(b);
    for (final (x, y, r) in const [
      (0.74, 0.26, 0.07),
      (0.60, 0.50, 0.065),
      (0.87, 0.44, 0.06),
      (0.74, 0.74, 0.075),
    ]) {
      b
        ..star(Offset(x, y), r + 0.02, _white)
        ..star(Offset(x, y), r, _red);
    }
  },
};

/// The ground of Australia's and New Zealand's.
void _southern(FlagBrush b) => b
  ..ground(_blue)
  ..unionJack(const Rect.fromLTWH(0, 0, 0.56, 0.50), 0.36);

void _korea(FlagBrush b) {
  const centre = Offset(0.5, 0.5);
  const r = 0.215;
  b
    ..ground(_white)
    ..turned(centre, 0.58, () {
      b
        ..circle(Offset.zero, r, _blue)
        ..canvas.drawArc(
          Rect.fromCircle(center: Offset.zero, radius: r),
          math.pi,
          math.pi,
          true,
          Paint()..color = _red,
        )
        ..circle(const Offset(-r / 2, 0), r / 2, _red)
        ..circle(const Offset(r / 2, 0), r / 2, _blue);
    });
  // The four corners' three bars each; those broken in two.
  for (final (angle, broken) in const [
    (-2.47, <int>{}),
    (-0.67, {-1, 1}),
    (0.67, {-1, 0, 1}),
    (2.47, {0}),
  ]) {
    b.turned(centre + Offset.fromDirection(angle, 0.355), angle, () {
      for (var i = -1; i < 2; i++) {
        final left = i * 0.05 - 0.017;
        if (broken.contains(i)) {
          b
            ..bar(left, -0.075, 0.034, 0.066, FlagColors.ink)
            ..bar(left, 0.009, 0.034, 0.066, FlagColors.ink);
        } else {
          b.bar(left, -0.075, 0.034, 0.15, FlagColors.ink);
        }
      }
    });
  }
}

void _china(FlagBrush b) {
  b
    ..ground(_red)
    ..star(const Offset(0.35, 0.42), 0.19, _gold);
  for (final at in const [
    Offset(0.60, 0.22),
    Offset(0.70, 0.36),
    Offset(0.70, 0.52),
    Offset(0.60, 0.66),
  ]) {
    b.star(at, 0.062, _gold, turn: 0.4);
  }
}

void _hongKong(FlagBrush b) {
  b.ground(_red);
  final petal = Path()
    ..moveTo(0, -0.03)
    ..cubicTo(-0.20, -0.12, -0.15, -0.33, 0.04, -0.34)
    ..cubicTo(0.10, -0.27, 0.02, -0.20, 0.07, -0.15)
    ..cubicTo(0.08, -0.08, 0.03, -0.05, 0, -0.03)
    ..close();
  for (var i = 0; i < 5; i++) {
    b.turned(
      const Offset(0.5, 0.5),
      i * math.pi * 2 / 5 + 0.25,
      () => b.fill(petal, _white),
    );
  }
}

void _macau(FlagBrush b) {
  b.ground(_green);
  for (final (angle, long) in const [(-0.75, 0.20), (0.75, 0.20), (0, 0.26)]) {
    b.turned(
      const Offset(0.5, 0.66),
      angle.toDouble(),
      () => b.fill(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(-0.13, -long * 0.55, 0, -long * 1.15)
          ..quadraticBezierTo(0.13, -long * 0.55, 0, 0)
          ..close(),
        _white,
      ),
    );
  }
  b
    ..star(const Offset(0.5, 0.22), 0.065, _gold)
    ..star(const Offset(0.32, 0.29), 0.045, _gold)
    ..star(const Offset(0.68, 0.29), 0.045, _gold)
    ..bar(0.28, 0.72, 0.44, 0.035, _white)
    ..bar(0.34, 0.79, 0.32, 0.03, _white);
}

void _singapore(FlagBrush b) {
  b
    ..bands(const [_red, _white])
    ..moon(const Offset(0.36, 0.28), 0.15, _white, bite: 0.135, aside: 0.06);
  for (var i = 0; i < 5; i++) {
    final angle = -math.pi / 2 + i * math.pi * 2 / 5;
    b.star(
      const Offset(0.56, 0.29) + Offset.fromDirection(angle, 0.085),
      0.036,
      _white,
    );
  }
}

void _malaysia(FlagBrush b) {
  b.ground(_white);
  for (var i = 0; i < 10; i += 2) {
    b.bar(0, i / 10, 1, 0.1, _red);
  }
  b
    ..bar(0, 0, 0.54, 0.6, _blue)
    ..moon(const Offset(0.25, 0.33), 0.14, _gold, bite: 0.115, aside: 0.04)
    ..star(const Offset(0.38, 0.33), 0.085, _gold, points: 9, inner: 0.5);
}

void _india(FlagBrush b) {
  const centre = Offset(0.5, 0.5);
  b
    ..bands(const [FlagColors.orange, _white, _green])
    ..canvas.drawCircle(
      centre,
      0.11,
      Paint()
        ..color = _blue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.03,
    );
  for (var i = 0; i < 6; i++) {
    final spoke = Offset.fromDirection(i * math.pi / 6, 0.1);
    b.line(centre - spoke, centre + spoke, 0.012, _blue);
  }
}

void _america(FlagBrush b) {
  b.ground(_white);
  for (var i = 0; i < 9; i += 2) {
    b.bar(0, i / 9, 1, 1 / 9, _red);
  }
  b.bar(0, 0, 0.52, 5 / 9, _blue);
  for (var y = 0; y < 4; y++) {
    for (var x = 0; x < 4; x++) {
      final at = Offset(0.10 + x * 0.115 + (y.isOdd ? 0.05 : 0), 0.09);
      b.star(at.translate(0, y * 0.125), 0.036, _white);
    }
  }
}

void _canada(FlagBrush b) {
  // Half the maple leaf, from its top; the other half is its mirror.
  const half = [
    Offset(0, -1),
    Offset(0.17, -0.66),
    Offset(0.38, -0.76),
    Offset(0.28, -0.26),
    Offset(0.52, -0.50),
    Offset(0.57, -0.36),
    Offset(0.88, -0.42),
    Offset(0.77, -0.12),
    Offset(0.94, -0.02),
    Offset(0.48, 0.32),
    Offset(0.54, 0.50),
    Offset(0.06, 0.42),
    Offset(0.05, 0.88),
  ];
  const centre = Offset(0.5, 0.5);
  b
    ..ground(_white)
    ..bar(0, 0, 0.24, 1, _red)
    ..bar(0.76, 0, 0.24, 1, _red)
    ..fill(
      Path()..addPolygon([
        for (final p in half) centre + p * 0.25,
        for (final p in half.reversed) centre + Offset(-p.dx, p.dy) * 0.25,
      ], true),
      _red,
    );
}
