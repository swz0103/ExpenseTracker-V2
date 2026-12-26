import 'dart:ui';

import 'scene_brush.dart';

const _light = SceneBrush.light;
const _snow = SceneBrush.snow;

/// The postcards of Europe, by currency ([SceneBrush]).
final europeScenes = <String, void Function(SceneBrush b)>{
  'EUR': _eiffel,
  'GBP': _bigBen,
  'CHF': _matterhorn,
  'CZK': _charlesBridge,
  'SEK': _cityHall,
  'NOK': _fjord,
  'DKK': _nyhavn,
  'PLN': _palaceOfCulture,
  'TRY': _blueMosque,
};

/// 艾菲爾鐵塔 over the roofs.
void _eiffel(SceneBrush b) {
  final w = b.width;
  final x = w - 50;
  b.sun(30, 46, onWide: (120, 60));
  for (final (left, high, wide) in [
    (0.0, 18.0, 24.0),
    (26.0, 24.0, 20.0),
    (48.0, 16.0, 26.0),
    (w - 26, 22.0, 26.0),
  ]) {
    b.shape([
      (left, 0),
      (left, high - 5),
      (left + 4, high),
      (left + wide - 4, high),
      (left + wide, high - 5),
      (left + wide, 0),
    ], b.far);
  }
  for (final side in const [-1.0, 1.0]) {
    b.fill(
      b.bent(
          (x, 74),
          [
            (x + side * 0.9, 70, x + side * 1.8, 66),
            (x + side * 4.5, 26, x + side * 21, 0),
          ],
        )
        ..lineTo(x + side * 11.5, b.ground)
        ..quadraticBezierTo(x + side * 4, b.ground - 18, x, b.ground - 34)
        ..close(),
      b.near,
    );
  }
  b
    ..line(x, 70, x, 80, 1.4, b.near)
    ..block(x - 5, x + 5, 44, b.near, from: 41.4)
    ..block(x - 10, x + 10, 23, b.near, from: 19.6)
    ..along(b.bent((x - 9.5, 0), [(x, 20, x + 9.5, 0)]), 2, b.near)
    ..street(b.near, 4);
}

/// 大笨鐘 by the river, parliament's gables behind it.
void _bigBen(SceneBrush b) {
  final x = b.width - 40;
  b.sun(34, 52, onWide: (134, 62));
  for (var i = 0; i < 6; i++) {
    final left = 8.0 + i * 15;
    b
      ..block(left, left + 13, 22, b.far)
      ..shape([(left + 3.5, 22), (left + 6.5, 32), (left + 9.5, 22)], b.far);
  }
  b
    ..block(x - 7, x + 7, 50, b.near)
    ..block(x - 9, x + 9, 58, b.near, from: 40)
    ..circle(x, 49, 6, _snow)
    ..line(x, 49, x, 53, 1.3, b.near)
    ..line(x, 49, x + 2.8, 47.6, 1.3, b.near)
    ..shape([(x - 9, 58), (x - 4.5, 68), (x + 4.5, 68), (x + 9, 58)], b.near)
    ..shape([(x - 4.5, 68), (x, 82), (x + 4.5, 68)], b.near);
  for (final side in const [-3.6, 0.0, 3.6]) {
    b.line(x + side, 36, x + side, 14, 1, b.mid);
  }
  b.water(b.mid);
}

/// 馬特洪峰 and a hut with its light on.
void _matterhorn(SceneBrush b) {
  final w = b.width;
  final hut = w - 46;
  final over = b.wide ? 50.0 : 0.0;
  b
    ..sun(w - 30, 56)
    ..shape([
      (-4, 0),
      (-4, 20),
      (22, 36),
      (46, 18),
      (w - 46, 26),
      (w - 22, 38),
      (w + 4, 20),
      (w + 4, 0),
    ], b.far);
  final horn = [
    for (final (x, high) in const [
      (18.0, 0.0),
      (46.0, 34.0),
      (62.0, 48.0),
      (72.0, 74.0),
      (80.0, 77.0),
      (86.0, 66.0),
      (96.0, 40.0),
      (126.0, 0.0),
    ])
      (x + over, high),
  ];
  b
    ..shape(horn, b.mid)
    ..inside(
      Path()..addPolygon([for (final (x, high) in horn) b.at(x, high)], true),
      () => b.shape([
        for (final (x, high) in const [
          (50.0, 84.0),
          (100.0, 84.0),
          (100.0, 50.0),
          (92.0, 44.0),
          (86.0, 54.0),
          (80.0, 38.0),
          (74.0, 52.0),
          (66.0, 40.0),
          (52.0, 34.0),
        ])
          (x + over, high),
      ], _snow),
    )
    ..block(hut - 11, hut + 11, 18, b.near)
    ..shape([(hut - 17, 16), (hut, 29), (hut + 17, 16)], b.near)
    ..block(hut - 3, hut + 3, 15, _light, from: 9)
    ..fir(14, 24)
    ..fir(w - 14, 26)
    ..street(b.near);
}

/// 查理大橋 and its tower, the castle on its hill.
void _charlesBridge(SceneBrush b) {
  final w = b.width;
  final x = w - 36;
  final castle = b.wide ? 122.0 : 59.0;
  b
    ..sun(26, 58, onWide: (156, 66))
    ..hills(
      (0, 22),
      [(castle - 9, 40, castle + 37, 24), (castle + 60, 12, w, 20)],
      b.far,
    )
    ..block(castle - 23, castle + 23, 40, b.far, from: 20);
  for (final spire in [castle - 7, castle + 3]) {
    b
      ..block(spire - 3.5, spire + 3.5, 52, b.far, from: 30)
      ..shape([(spire - 4, 52), (spire, 68), (spire + 4, 52)], b.far);
  }
  // The bridge, with the river through its arches.
  b.block(0, w, 22, b.mid);
  for (var left = 6.0; left < x - 16; left += 30) {
    b.fill(
      b.bent((left, 0), const [])
        ..lineTo(left, b.ground - 6)
        ..cubicTo(
          left,
          b.ground - 19,
          left + 22,
          b.ground - 19,
          left + 22,
          b.ground - 6,
        )
        ..lineTo(left + 22, b.ground)
        ..close(),
      b.colors.below,
    );
  }
  for (final statue in const [32.0, 62.0, 92.0]) {
    b
      ..block(statue - 1.6, statue + 1.6, 29, b.mid, from: 22, round: 1.6)
      ..circle(statue, 31, 1.7, b.mid);
  }
  b
    ..block(x - 13, x + 13, 54, b.near)
    ..shape([(x - 13, 54), (x - 5, 74), (x + 5, 74), (x + 13, 54)], b.near)
    ..line(x - 5, 74, x - 5, 80, 1.3, b.near)
    ..line(x + 5, 74, x + 5, 80, 1.3, b.near)
    ..block(x - 6, x + 6, 32, _light, from: 22, round: 6);
  for (final side in const [-13.0, 13.0]) {
    b
      ..block(x + side - 2.4, x + side + 2.4, 60, b.near, from: 48)
      ..shape([(x + side - 3, 60), (x + side, 70), (x + side + 3, 60)], b.near);
  }
  for (final side in const [-5.0, 5.0]) {
    b.block(x + side - 2, x + side + 2, 47, b.mid, from: 38, round: 2);
  }
  b.water(b.near, 7);
}

/// 斯德哥爾摩市政廳 by the water, three crowns at its top.
void _cityHall(SceneBrush b) {
  final w = b.width;
  final x = w - 34;
  b.sun(28, 56, onWide: (128, 62));
  for (final (left, high, wide) in const [
    (2.0, 22.0, 13.0),
    (16.0, 27.0, 12.0),
    (29.0, 20.0, 14.0),
    (44.0, 25.0, 12.0),
  ]) {
    b
      ..block(left, left + wide, high, b.far)
      ..shape([
        (left, high),
        (left + wide / 2, high + 8),
        (left + wide, high),
      ], b.far);
  }
  b
    ..line(50, 33, 50, b.wide ? 37 : 48, 1.2, b.far)
    ..block(78, x, 28, b.mid)
    ..shape([(75, 28), (81, 35), (x, 35), (x, 28)], b.near);
  for (var left = 82.0; left < x - 16; left += 10) {
    b.block(left, left + 5, 21, b.near, from: 9, round: 2.5);
  }
  b
    ..shape([(x - 11, 0), (x - 9, 58), (x + 9, 58), (x + 11, 0)], b.near)
    ..block(x - 10.5, x + 10.5, 60, b.near, from: 56.5);
  for (final side in const [-6.0, 0.0, 6.0]) {
    b.line(x + side, 60, x + side, 67, 2, b.near);
  }
  b
    ..shape([(x - 9, 66), (x - 4, 72), (x + 4, 72), (x + 9, 66)], b.near)
    ..line(x, 72, x, 80, 1.4, b.near)
    ..circle(x - 3.2, 80, 1.7, _light)
    ..circle(x + 3.2, 80, 1.7, _light)
    ..circle(x, 83, 1.7, _light);
  for (final high in const [50.0, 41.0, 32.0]) {
    b.block(x - 2, x + 2, high, _light, from: high - 5, round: 2);
  }
  b.water(b.mid, 10);
}

/// 峽灣: cliffs to the water, and a wooden church on the shore.
void _fjord(SceneBrush b) {
  final w = b.width;
  // The cliff the words are over is lower.
  final low = b.wide ? 0.5 : 1.0;
  b
    ..sun(w - 92, 50, onWide: (150, 58))
    ..hills((40, 12), [(80, 36, 110, 18), (140, 8, w - 20, 28)], b.far);
  final left = [
    for (final (x, high) in const [
      (-4.0, 0.0),
      (-4.0, 66.0),
      (14.0, 72.0),
      (28.0, 62.0),
      (42.0, 56.0),
      (52.0, 34.0),
      (68.0, 20.0),
      (78.0, 0.0),
    ])
      (x, high * low),
  ];
  final right = [
    (w + 4, 0.0),
    (w + 4, 74.0),
    (w - 14, 76.0),
    (w - 26, 58.0),
    (w - 40, 48.0),
    (w - 50, 22.0),
    (w - 66, 0.0),
  ];
  for (final cliff in [left, right]) {
    b
      ..shape(cliff, b.mid)
      ..inside(
        Path()
          ..addPolygon([for (final (x, high) in cliff) b.at(x, high)], true),
        () => b
          ..shape([
            for (final (x, high) in const [
              (-6.0, 80.0),
              (32.0, 80.0),
              (36.0, 58.0),
              (26.0, 52.0),
              (18.0, 60.0),
              (8.0, 48.0),
              (-6.0, 56.0),
            ])
              (x, high * low),
          ], _snow)
          ..shape([
            (w + 6, 84),
            (w - 24, 84),
            (w - 30, 54),
            (w - 20, 48),
            (w - 12, 62),
            (w - 4, 52),
            (w + 6, 60),
          ], _snow),
      );
  }
  b.water(b.near, 11);
  _stave(b, b.wide ? 112.0 : 86.0);
}

/// The church on the shore, [x] its middle: three roofs, one on another.
void _stave(SceneBrush b, double x) {
  b
    ..hills((x - 34, 8), [(x, 16, x + 34, 8)], b.near)
    ..block(x - 15, x + 15, 16, b.near, from: 6);
  for (final (half, from, high) in const [
    (19.0, 14.0, 26.0),
    (12.5, 25.0, 37.0),
    (6.5, 36.0, 47.0),
  ]) {
    b
      ..block(
        x - half * 0.62,
        x + half * 0.62,
        from + 3,
        b.near,
        from: from - 4,
      )
      ..shape([(x - half, from), (x, high), (x + half, from)], b.near);
  }
  b
    ..line(x, 46, x, 54, 1.4, b.near)
    ..block(x - 2.8, x + 2.8, 14, _light, from: 7, round: 2.8);
}

/// 新港: gabled houses along the quay, masts before them.
void _nyhavn(SceneBrush b) {
  final w = b.width;
  b.sun(24, 60, onWide: (146, 70));
  final wide = (w + 6) / 7;
  for (final (i, high) in [
    24.0,
    if (b.wide) 26.0 else 32.0,
    27.0,
    38.0,
    30.0,
    42.0,
    34.0,
  ].indexed) {
    final x = i * wide - 3;
    final color = const [0, 3, 5].contains(i)
        ? b.near
        : i.isEven
        ? b.mid
        : b.far;
    b
      ..block(x, x + wide - 1, high, color)
      ..shape([
        (x, high),
        (x + wide * 0.28, high + 11),
        (x + wide * 0.72, high + 11),
        (x + wide - 1, high),
      ], color);
    for (var floor = high - 4; floor > 15; floor -= 9) {
      for (final across in const [0.18, 0.44, 0.70]) {
        final lit = (i + floor.round() + (across * 10).round()) % 5 == 0;
        b.block(
          x + wide * across,
          x + wide * across + 3.4,
          floor,
          lit ? _light : b.colors.below,
          from: floor - 5,
        );
      }
    }
  }
  b.water(b.near, 9);
  for (final (x, high) in [(b.wide ? 114.0 : 58.0, 52.0), (w - 58, 64.0)]) {
    b
      ..line(x, 9, x, high, 1.6, b.near)
      ..line(x, high - 3, x - 17, 10, 0.8, b.near)
      ..line(x, high - 3, x + 17, 10, 0.8, b.near)
      ..shape([(x - 20, 14), (x + 21, 14), (x + 15, 5), (x - 15, 5)], _light);
  }
}

/// 科學文化宮, the tallest of 華沙.
void _palaceOfCulture(SceneBrush b) {
  final w = b.width;
  final x = w - 58;
  b
    ..sun(30, 54, onWide: (122, 62))
    ..skyline([
      (0, 18, 14),
      (16, 30, 11),
      (29, 22, 13),
      (46, 36, 12),
      (w - 16, 26, 16),
    ]);
  for (final (half, high) in const [
    (42.0, 16.0),
    (28.0, 24.0),
    (15.0, 48.0),
    (10.5, 57.0),
    (6.5, 63.0),
  ]) {
    b.block(x - half, x + half, high, b.near);
  }
  for (final (side, from) in const [
    (-40.0, 16.0),
    (40.0, 16.0),
    (-26.0, 24.0),
    (26.0, 24.0),
    (-13.0, 48.0),
    (13.0, 48.0),
  ]) {
    b.shape([
      (x + side - 2, from),
      (x + side, from + 7),
      (x + side + 2, from),
    ], b.near);
  }
  b
    ..shape([(x - 5, 63), (x - 1, 74), (x + 1, 74), (x + 5, 63)], b.near)
    ..line(x, 72, x, 86, 1.4, b.near)
    ..circle(x, 53, 3.2, _light);
  for (final side in const [-9.0, -4.5, 0.0, 4.5, 9.0]) {
    b.line(x + side, 44, x + side, 27, 1.2, b.mid);
  }
  for (final side in const [-36.0, -29.0, -22.0, 22.0, 29.0, 36.0]) {
    b.line(x + side, 12, x + side, 7, 1.6, b.mid);
  }
  b.street(b.near);
}

/// 藍色清真寺: dome over dome, among its minarets.
void _blueMosque(SceneBrush b) {
  final w = b.width;
  final x = w - 72;
  void dome(double at, double from, double half, double high, Color color) => b
    ..fill(
      b.bent((at - half, from), const [])
        ..cubicTo(
          at - half,
          b.ground - from - high * 1.32,
          at + half,
          b.ground - from - high * 1.32,
          at + half,
          b.ground - from,
        )
        ..close(),
      color,
    )
    ..line(at, from + high * 0.9, at, from + high + 5, 1.1, color);
  void minaret(double at, double high, Color color) => b
    ..block(at - 1.9, at + 1.9, high, color)
    ..block(at - 3.2, at + 3.2, high * 0.55, color, from: high * 0.55 - 2)
    ..block(at - 3.2, at + 3.2, high * 0.78, color, from: high * 0.78 - 2)
    ..shape([(at - 2.4, high), (at, high + 15), (at + 2.4, high)], color);

  b
    ..sun(28, 54, onWide: (175, 74))
    ..hills((0, 16), [(40, 26, 84, 12), (140, 4, w, 20)], b.far);
  minaret(x - 34, 50, b.mid);
  minaret(x + 34, 50, b.mid);
  b.block(x - 38, x + 38, 18, b.near);
  dome(x - 27, 18, 10, 8, b.near);
  dome(x + 27, 18, 10, 8, b.near);
  b.block(x - 25, x + 25, 24, b.near);
  dome(x - 13, 24, 13, 11, b.near);
  dome(x + 13, 24, 13, 11, b.near);
  b.block(x - 16, x + 16, 34, b.near);
  dome(x, 34, 17, 16, b.near);
  minaret(x - 50, 58, b.near);
  minaret(x + 50, 58, b.near);
  for (var i = -4; i <= 4; i++) {
    b.block(
      x + i * 8 - 2.2,
      x + i * 8 + 2.2,
      13,
      i == 0 ? _light : b.mid,
      from: 5,
      round: 2.2,
    );
  }
  for (final side in const [-9.0, -3.0, 3.0, 9.0]) {
    b.block(x + side - 1.3, x + side + 1.3, 32, _light, from: 28, round: 1.3);
  }
  b.street(b.near);
}
