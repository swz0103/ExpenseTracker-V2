import 'dart:ui';

import 'scene_brush.dart';

const _light = SceneBrush.light;
const _snow = SceneBrush.snow;

/// The postcards of the Americas and Oceania, by currency ([SceneBrush]).
final farScenes = <String, void Function(SceneBrush b)>{
  'USD': _goldenGate,
  'CAD': _rockies,
  'MXN': _chichenItza,
  'AUD': _operaHouse,
  'NZD': _sheep,
};

/// 金門大橋.
void _goldenGate(SceneBrush b) {
  final w = b.width;
  final from = b.wide ? 106.0 : 48.0;
  final to = w - 34;
  b
    ..sun(30, 50, onWide: (151, 62))
    ..hills((0, 16), [(24, 34, 52, 18), (110, 10, w, 30)], b.far)
    ..along(
      b.bent(
        (-8, 26),
        [
          (b.wide ? 82 : 22, b.wide ? 16 : 32, from, 62),
          ((from + to) / 2, -10, to, 62),
          (to + 14, 36, w + 14, 28),
        ],
      ),
      1.8,
      b.near,
    );
  for (var x = from + 7; x < to - 3; x += 7) {
    final part = (x - from) / (to - from);
    final rest = 1 - part;
    final high = rest * rest * 62 - 20 * part * rest + part * part * 62;
    if (high > 20) b.line(x, high, x, 19, 0.9, b.near.withValues(alpha: 0.55));
  }
  for (final x in [from, to]) {
    b
      ..block(x - 4.5, x - 1.5, 66, b.near)
      ..block(x + 1.5, x + 4.5, 66, b.near);
    for (final high in const [62.0, 48.0, 34.0]) {
      b.block(x - 4, x + 4, high, b.near, from: high - 2.6);
    }
  }
  b
    ..block(0, w, 20, b.near, from: 16.6)
    ..water(b.mid, 8);
}

/// 洛磯山 behind firs.
void _rockies(SceneBrush b) {
  final w = b.width;
  final over = b.wide ? 38.0 : 0.0;
  final range = Path()
    ..addPolygon([
      b.at(-4, 0),
      b.at(38, b.wide ? 36 : 42),
      b.at(54 + over / 4, b.wide ? 24 : 28),
      b.at(92 + over, 64),
      b.at(w + 20, 0),
    ], true);
  b
    ..sun(30, 56, onWide: (w - 32, 68))
    ..fill(range, b.far)
    ..inside(
      range,
      () => b.shape([
        for (final (x, high) in const [
          (70.0, 70.0),
          (114.0, 70.0),
          (112.0, 46.0),
          (102.0, 50.0),
          (95.0, 42.0),
          (87.0, 50.0),
          (78.0, 44.0),
        ])
          (x + over, high),
      ], _snow),
    );
  for (final (x, high) in [
    (12.0, 30.0),
    (28.0, 22.0),
    (w - 58, 26.0),
    (w - 40, 38.0),
    (w - 20, 30.0),
  ]) {
    b.fir(x, high, from: 6);
  }
  b.street(b.near, 7);
}

/// 奇琴伊察: the pyramid and its stairs, a cactus beside it.
void _chichenItza(SceneBrush b) {
  final w = b.width;
  final x = w - 76;
  b
    ..sun(28, 54, onWide: (114, 60))
    ..hills((0, 12), [(46, 24, 92, 12), (150, 4, w, 20)], b.far);
  for (var i = 0; i < 7; i++) {
    final half = 55 - i * 6.2;
    final from = 4 + i * 7.0;
    b
      ..block(x - half, x + half, from + 7, b.near, from: from)
      ..block(x - half, x + half, from + 7, b.mid, from: from + 5.8);
  }
  b
    ..block(x - 13, x + 13, 65, b.near, from: 53)
    ..block(x - 15, x + 15, 67, b.near, from: 63.5)
    ..block(x - 3.2, x + 3.2, 61, _light, from: 53)
    ..shape([(x - 11, 4), (x - 7, 53), (x + 7, 53), (x + 11, 4)], b.mid);
  for (var high = 8.0; high < 52; high += 4) {
    final half = 10.6 - high * 0.075;
    b.line(x - half + 1, high, x + half - 1, high, 0.9, b.near);
  }
  final cactus = w - 12;
  b
    ..line(cactus, 6, cactus, 34, 5, b.near)
    ..along(
      b.bent((cactus, 16), [(cactus - 9, 15, cactus - 9, 25)]),
      3.6,
      b.near,
    )
    ..along(
      b.bent((cactus, 12), [(cactus + 8, 11, cactus + 8, 20)]),
      3.6,
      b.near,
    )
    ..street(b.near);
}

/// 雪梨歌劇院, the harbour bridge behind it.
void _operaHouse(SceneBrush b) {
  final w = b.width;
  b
    ..sun(30, 50, onWide: (w - 24, 62))
    ..along(b.bent((-10, 10), [(42, 62, 98, 10)]), 3, b.far);
  for (var x = 2.0; x < 92; x += 8) {
    final part = (x + 10) / 108;
    final rest = 1 - part;
    final high = rest * rest * 10 + 2 * part * rest * 62 + part * part * 10;
    b.line(x, high, x, 13, 1, b.far);
  }
  b.block(0, 100, 16, b.far, from: 13);
  void sail(double x, double wide, double high, Color color) => b.fill(
    b.bent(
      (x, 12),
      [
        (x + wide * 0.1, 12 + high * 0.8, x + wide, 12 + high),
        (x + wide * 1.05, 12 + high * 0.4, x + wide * 0.8, 12),
      ],
    )..close(),
    color,
  );
  sail(62, 28, 30, b.mid);
  sail(80, 34, 44, b.near);
  sail(104, 26, 32, b.mid);
  sail(122, 20, 22, b.near);
  b
    ..block(56, w, 13, b.near, from: 7)
    ..water(b.mid, 8);
}

/// 南島: sheep on a hill, the Southern Alps behind them.
void _sheep(SceneBrush b) {
  final w = b.width;
  final over = b.wide ? 36.0 : 0.0;
  final alps = Path()
    ..addPolygon([
      for (final (x, high) in [
        (-4.0, 16.0),
        (22.0, 34.0),
        (36 + over * 0.8, 28.0),
        (66 + over, 58.0),
        (82 + over, 42.0),
        (104 + over, 68.0),
        (128 + over, 40.0),
        (146 + over, 50.0),
        (w + 4, 22.0),
        (w + 4, 0.0),
        (-4.0, 0.0),
      ])
        b.at(x, high),
    ], true);
  b
    ..sun(w - 24, 62)
    ..fill(alps, b.far)
    ..inside(
      alps,
      () => b
        ..shape([
          for (final (x, high) in const [
            (44.0, 74.0),
            (84.0, 74.0),
            (80.0, 40.0),
            (72.0, 46.0),
            (66.0, 38.0),
            (58.0, 46.0),
            (50.0, 38.0),
          ])
            (x + over, high),
        ], _snow)
        ..shape([
          for (final (x, high) in const [
            (84.0, 74.0),
            (126.0, 74.0),
            (122.0, 46.0),
            (114.0, 52.0),
            (106.0, 42.0),
            (98.0, 52.0),
            (88.0, 44.0),
          ])
            (x + over, high),
        ], _snow),
    )
    ..hills((0, 26), [(40, 34, 90, 18), (140, 6, w, 24)], b.mid)
    ..hills((0, 8), [(50, 10, 96, 16), (150, 24, w, 12)], b.near);
  for (final (x, high, size) in [
    (w - 92, 18.0, 0.8),
    (w - 60, 22.0, 1.0),
    (w - 30, 19.0, 0.85),
  ]) {
    for (final leg in const [-4.0, -1.6, 2.4, 4.6]) {
      b.line(
        x + leg * size,
        high,
        x + leg * size,
        high - 5 * size,
        1.4 * size,
        _light,
      );
    }
    for (final (dx, dy, r) in const [
      (-4.0, 3.0, 4.2),
      (0.0, 4.6, 4.8),
      (4.2, 3.2, 4.2),
      (0.0, 1.8, 4.6),
    ]) {
      b.circle(x + dx * size, high + dy * size, r * size, _snow);
    }
    b.circle(x - 8.4 * size, high + 5 * size, 2.5 * size, _light);
  }
}
