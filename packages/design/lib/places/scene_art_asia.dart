import 'dart:ui';

import 'scene_brush.dart';

const _light = SceneBrush.light;
const _snow = SceneBrush.snow;

/// The postcards of Asia, by currency ([SceneBrush]).
final asiaScenes = <String, void Function(SceneBrush b)>{
  'JPY': _fuji,
  'KRW': _palace,
  'CNY': _greatWall,
  'HKD': _harbour,
  'MOP': _saintPaul,
  'THB': _chedis,
  'VND': _halong,
  'SGD': _marina,
  'MYR': _twinTowers,
  'IDR': _borobudur,
  'PHP': _mayon,
  'INR': _tajMahal,
};

/// 富士山, and beside it, where there is room, a gate in the water.
void _fuji(SceneBrush b) {
  final w = b.width;
  b.sun(w - 36, 60, half: 13);
  final x = b.wide ? w - 182 : 0.0;
  if (b.wide) {
    b.hills((0, 20), [(40, 34, 84, 16), (150, 6, w, 24)], b.far);
  }
  final mountain = b.bent((x - 6, 0), [(x + 48, 14, x + 74, 58)])
    ..lineTo(x + 90, b.ground - 58)
    ..quadraticBezierTo(x + 116, b.ground - 14, w + 12, b.ground)
    ..close();
  b
    ..fill(mountain, b.mid)
    ..inside(
      mountain,
      () => b.shape([
        (x + 60, 62),
        (x + 104, 62),
        (x + 104, 42),
        (x + 97, 34),
        (x + 91, 41),
        (x + 85, 31),
        (x + 79, 40),
        (x + 72, 32),
        (x + 66, 38),
        (x + 56, 34),
      ], _snow),
    )
    ..water(b.near);
  if (!b.wide) return;
  const gate = 92.0;
  b
    ..line(gate - 6.8, 25, gate - 8, 5, 2.4, _light)
    ..line(gate + 6.8, 25, gate + 8, 5, 2.4, _light)
    ..fill(
      b.bent((gate - 14, 28.5), [(gate, 25.5, gate + 14, 28.5)])
        ..lineTo(gate + 13, b.ground - 25)
        ..quadraticBezierTo(gate, b.ground - 22.5, gate - 13, b.ground - 25)
        ..close(),
      _light,
    )
    ..line(gate - 9.5, 19.5, gate + 9.5, 19.5, 2, _light);
}

/// 景福宮 under 南山 and its tower.
void _palace(SceneBrush b) {
  final w = b.width;
  final x = b.wide ? 100.0 : 56.0;
  final tower = w - 34;
  b
    ..sun(32, 54, onWide: (154, 64))
    ..hills((0, 18), [(60, 26, w - 44, 42), (w - 16, 42, w, 28)], b.far)
    ..block(tower - 1.8, tower + 1.8, 66, b.mid, from: 38)
    ..block(tower - 7, tower + 7, 63, b.mid, from: 55, round: 3)
    ..line(tower, 64, tower, 80, 1.5, b.mid);
  void roof(double high, double half) => b.fill(
    b.bent(
        (x - half, high + 3),
        [(x - half * 0.62, high + 3, x - half * 0.55, high + 9)],
      )
      ..lineTo(x + half * 0.55, b.ground - high - 9)
      ..quadraticBezierTo(
        x + half * 0.62,
        b.ground - high - 3,
        x + half,
        b.ground - high - 3,
      )
      ..quadraticBezierTo(
        x + half * 0.8,
        b.ground - high + 2.5,
        x + half * 0.6,
        b.ground - high + 2.5,
      )
      ..lineTo(x - half * 0.6, b.ground - high + 2.5)
      ..quadraticBezierTo(
        x - half * 0.8,
        b.ground - high + 2.5,
        x - half,
        b.ground - high - 3,
      )
      ..close(),
    b.near,
  );

  roof(33, 26);
  b.block(x - 15, x + 15, 31, b.near, from: 22);
  roof(20, 38);
  b.block(x - 22, x + 22, 16, b.mid, from: 4);
  for (var i = 0; i < 6; i++) {
    b.block(x - 24 + i * 9.2, x - 21 + i * 9.2, 18, b.near, from: 4);
  }
  b.street(b.near);
}

/// 長城 along its ridge.
void _greatWall(SceneBrush b) {
  final w = b.width;
  final over = b.wide ? 52.0 : 0.0;
  Path ridge() => b.bent(
    (-4, 8),
    [
      (30 + over, 14, 50 + over, 32),
      (78 + over, 44, 100 + over, 24),
      (124 + over, 8, w + 6, 20),
    ],
  );
  b
    ..sun(w - 30, 58)
    ..hills(
      (0, b.wide ? 22 : 34),
      [(30, b.wide ? 38 : 58, 66 + over, 34), (100 + over, 14, w, 42)],
      b.far,
    )
    ..fill(
      ridge()
        ..lineTo(w + 6, b.ground)
        ..lineTo(-4, b.ground)
        ..close(),
      b.mid,
    )
    ..along(ridge(), 6, b.near, flat: true);
  for (final p in b.steps(ridge(), 7)) {
    b.canvas.drawRect(
      Rect.fromLTWH(p.dx - 1.8, p.dy - 6, 3.6, 4),
      Paint()..color = b.near,
    );
  }
  for (final (x, high) in [(56 + over, 35.0), (118 + over, 15.0)]) {
    b.block(x - 8, x + 8, high + 14, b.near, from: high - 6);
    for (final left in const [-8.0, -2.0, 4.0]) {
      b.block(x + left, x + left + 4, high + 18, b.near, from: high + 13);
    }
    b.block(x - 2, x + 2, high + 7, b.mid, from: high, round: 2);
  }
}

/// 維多利亞港: the towers of 中環 and a junk.
void _harbour(SceneBrush b) {
  final w = b.width;
  final bank = b.wide ? 106.0 : 58.0;
  b
    ..sun(26, 56, half: 10, onWide: (w - 34, 66))
    ..skyline([
      (4, 26, 13),
      (19, 36, 11),
      (32, 30, 14),
      if (b.wide) ...[(52, 22, 12), (70, 34, 11), (84, 26, 12)],
      (bank + 14, 34, 13),
      (bank + 50, 36, 12),
      (w - 30, 30, 14),
      (w - 14, 40, 14),
    ])
    ..shape([
      (bank - 8, 0),
      (bank - 8, 40),
      (bank, 58),
      (bank + 8, 40),
      (bank + 8, 0),
    ], b.mid)
    ..line(bank - 8, 40, bank + 8, 22, 1.2, b.far)
    ..line(bank + 8, 40, bank - 8, 22, 1.2, b.far)
    ..line(bank - 3, 54, bank - 3, 66, 1.2, b.mid)
    ..line(bank + 3, 54, bank + 3, 66, 1.2, b.mid)
    ..block(bank + 32, bank + 46, 66, b.mid, round: 6)
    ..block(bank + 62, bank + 74, 26, b.mid, round: 1.5)
    ..water(b.near, 11)
    ..boat(w - 40, 15, long: 34);
}

/// 大三巴牌坊 at the top of its steps, 澳門塔 far off.
void _saintPaul(SceneBrush b) {
  final w = b.width;
  final x = w - 62;
  final tower = b.wide ? 116.0 : 60.0;
  b
    ..sun(28, 54, onWide: (w - 16, 68))
    ..hills((0, 14), [(50, 30, 104, 16), (150, 8, w, 22)], b.far)
    ..line(tower, 0, tower, 66, 3.2, b.far)
    ..block(tower - 7, tower + 7, 50, b.far, from: 44, round: 3)
    ..line(tower, 60, tower, 76, 1.2, b.far);
  for (final (half, from, high) in const [
    (30.0, 14.0, 34.0),
    (29.0, 34.0, 49.0),
    (18.0, 49.0, 61.0),
  ]) {
    b
      ..block(x - half, x + half, high, b.near, from: from)
      ..block(x - half - 2, x + half + 2, high + 1.5, b.near, from: high - 1.5);
  }
  b
    ..shape([(x - 20, 62), (x, 74), (x + 20, 62)], b.near)
    ..line(x, 72, x, 82, 1.6, b.near)
    ..line(x - 3, 79, x + 3, 79, 1.6, b.near);
  for (final side in const [-29.0, 29.0]) {
    b.line(x + side, 50, x + side, 57, 2, b.near);
  }
  b.block(x - 5, x + 5, 29, _light, from: 14, round: 5);
  for (final side in const [-18.0, 18.0]) {
    b.block(x + side - 3.5, x + side + 3.5, 26, b.mid, from: 14, round: 3.5);
  }
  for (final door in const [-20.0, -10.0, 0.0, 10.0, 20.0]) {
    b.block(x + door - 2.6, x + door + 2.6, 45, b.mid, from: 37, round: 2.6);
  }
  b.block(x - 3, x + 3, 58, b.mid, from: 51, round: 3);
  for (final (i, half) in const [34.0, 38.0, 42.0].indexed) {
    b.block(x - half, x + half, 14 - i * 4.0, b.near);
  }
  b.street(b.near, 4);
}

/// 阿瑜陀耶's three chedis.
void _chedis(SceneBrush b) {
  final w = b.width;
  void chedi(double x, double high, double half, Color color) {
    // The left side from the ground to the tip; the right is its mirror.
    Path side(double turn) {
      double across(double part) => x + part * half * turn;
      return b.bent((across(1), 0), const [])
        ..lineTo(across(1), b.ground - 7)
        ..lineTo(across(0.8), b.ground - 7)
        ..lineTo(across(0.8), b.ground - 13)
        ..quadraticBezierTo(
          across(0.62),
          b.ground - 15,
          across(0.56),
          b.ground - high * 0.42,
        )
        ..quadraticBezierTo(
          across(0.16),
          b.ground - high * 0.55,
          across(0.10),
          b.ground - high * 0.62,
        )
        ..lineTo(x, b.ground - high)
        ..lineTo(x, b.ground)
        ..close();
    }

    b.fill(Path.combine(PathOperation.union, side(-1), side(1)), color);
  }

  b.sun(32, 54, onWide: (136, 66));
  chedi(b.wide ? 108 : 64, 48, 17, b.far);
  chedi(w - 14, 50, 17, b.mid);
  chedi(w - 50, 78, 25, b.near);
  b.street(b.near);
}

/// 下龍灣: rocks out of the sea, and a boat between them.
void _halong(SceneBrush b) {
  final w = b.width;
  void rock(double x, double wide, double high, Color color) => b.fill(
    b.bent((x, 0), const [])
      ..cubicTo(
        x + wide * 0.02,
        b.ground - high * 0.8,
        x + wide * 0.18,
        b.ground - high,
        x + wide * 0.42,
        b.ground - high,
      )
      ..cubicTo(
        x + wide * 0.72,
        b.ground - high,
        x + wide * 0.80,
        b.ground - high * 0.6,
        x + wide * 0.86,
        b.ground - high * 0.45,
      )
      ..cubicTo(
        x + wide * 0.94,
        b.ground - high * 0.3,
        x + wide,
        b.ground - high * 0.1,
        x + wide,
        b.ground,
      )
      ..close(),
    color,
  );

  b.sun(30, 52, onWide: (120, 62));
  rock(48, 34, 34, b.far);
  rock(w - 34, 40, 44, b.far);
  rock(-14, 44, 30, b.mid);
  rock(w - 74, 46, 62, b.mid);
  b
    ..water(b.near, 10)
    ..boat(w - 104, 13);
}

/// 濱海灣: three towers under one roof.
void _marina(SceneBrush b) {
  final left = b.wide ? 108.0 : 64.0;
  b
    ..sun(28, 54, onWide: (b.width - 18, 66))
    ..skyline([
      (4, 20, 12),
      (18, 30, 11),
      (31, 24, 13),
      (46, 34, 9),
      if (b.wide) ...[(58, 22, 13), (74, 30, 11), (88, 20, 14)],
    ]);
  for (final x in [left + 8, left + 30, left + 52]) {
    b.fill(
      b.bent((x, 0), [(x + 1, 30, x + 4, 50)])
        ..lineTo(x + 13, b.ground - 50)
        ..lineTo(x + 14, b.ground)
        ..close(),
      b.near,
    );
    for (var high = 44.0; high > 12; high -= 6) {
      b.line(x + 5, high, x + 12, high, 1, b.mid);
    }
  }
  b
    ..fill(
      b.bent(
          (left, 57),
          [(left + 40, 60, left + 80, 58), (left + 72, 50, left + 60, 50)],
        )
        ..lineTo(left + 10, b.ground - 50)
        ..close(),
      b.near,
    )
    ..water(b.mid);
}

/// 雙峰塔 and the bridge between them.
void _twinTowers(SceneBrush b) {
  final w = b.width;
  b
    ..sun(30, 54, onWide: (112, 62))
    ..skyline([
      (2, 20, 14),
      (18, 32, 12),
      (32, 24, 14),
      (50, 36, 11),
      (w - 28, 28, 14),
      (w - 13, 20, 14),
    ]);
  for (final x in [w - 88, w - 46]) {
    b.line(x, 68, x, 82, 1.4, b.near);
    for (final (half, high) in const [(9.5, 38.0), (8.0, 52.0), (6.0, 62.0)]) {
      b.block(x - half, x + half, high, b.near, round: 1.5);
    }
    b.shape([(x - 5, 62), (x, 74), (x + 5, 62)], b.near);
    for (var high = 48.0; high > 8; high -= 6) {
      b.line(x - 5.5, high, x + 5.5, high, 1, b.mid);
    }
  }
  b
    ..block(w - 80, w - 54, 33, b.near, from: 29)
    ..line(w - 67, 29, w - 76, 14, 1.6, b.near)
    ..line(w - 67, 29, w - 58, 14, 1.6, b.near)
    ..street(b.near);
}

/// 婆羅浮屠: its terraces and bells, a volcano smoking behind it.
void _borobudur(SceneBrush b) {
  final w = b.width;
  final x = w - 66;
  void bell(double at, double from, double half, Color color) => b
    ..fill(
      b.bent(
          (at - half, from),
          [(at - half, from + half * 1.7, at - half * 0.22, from + half * 1.8)],
        )
        ..lineTo(at + half * 0.22, b.ground - from - half * 1.8)
        ..quadraticBezierTo(
          at + half,
          b.ground - from - half * 1.7,
          at + half,
          b.ground - from,
        )
        ..close(),
      color,
    )
    ..line(at, from + half * 1.7, at, from + half * 2.8, half * 0.28, color);

  final peak = b.wide ? 98.0 : 36.0;
  b
    ..sun(w - 24, 66)
    ..shape([
      (peak - 56, 0),
      (peak - 6, 46),
      (peak + 6, 46),
      (peak + 64, 0),
    ], b.far)
    ..circle(peak + 2, 53, 4, b.far)
    ..circle(peak + 8, 59, 5.5, b.far)
    ..circle(peak + 17, 64, 6.5, b.far);
  for (final (i, half) in const [55.0, 46.0, 37.0, 28.0].indexed) {
    final from = 4 + i * 8.0;
    b
      ..block(x - half, x + half, from + 8, b.near, from: from - 1)
      ..block(x - half + 2, x + half - 2, from + 4.6, b.mid, from: from + 2.4);
  }
  for (final (from, sides) in const [
    (12.0, [-50.5, 50.5]),
    (20.0, [-41.5, 41.5]),
    (28.0, [-32.5, 32.5]),
    (36.0, [-22.0, 22.0]),
  ]) {
    for (final side in sides) {
      bell(x + side, from, 3.5, b.near);
    }
  }
  bell(x, 36, 11.5, b.near);
  b
    ..block(x - 4, x + 4, 28, _light, from: 4, round: 4)
    ..street(b.near);
}

/// 馬永火山, the most even of cones, behind palms.
void _mayon(SceneBrush b) {
  final w = b.width;
  final cone = b.bent((26, 0), [(82, 16, 104, 66)])
    ..lineTo(112, b.ground - 66)
    ..quadraticBezierTo(w - 66, b.ground - 16, w - 4, b.ground)
    ..close();
  b
    ..sun(30, 56, onWide: (164, 68))
    ..circle(114, 74, 4.5, b.far)
    ..circle(121, 80, 6, b.far)
    ..circle(131, 84, 7, b.far)
    ..hills((0, 16), [(24, 26, 60, 12), (120, 0, w, 26)], b.far)
    ..fill(cone, b.mid)
    ..inside(
      cone,
      () => b.shape(const [
        (92, 70),
        (124, 70),
        (120, 50),
        (113, 56),
        (109, 40),
        (104, 54),
        (96, 46),
      ], b.far),
    )
    ..hills((0, 7), [(w * 0.4, 13, w * 0.7, 7), (w * 0.9, 4, w, 9)], b.near);
  for (final (foot, high, lean) in [
    (w - 32.0, 40.0, -9.0),
    (w - 20.0, 29.0, 6.0),
  ]) {
    final top = foot + lean;
    b.along(b.bent((foot, 4), [(foot, high * 0.6, top, high)]), 2.4, b.near);
    for (final (dx, dy) in const [
      (-15.0, -5.0),
      (-12.0, 5.0),
      (-3.0, 10.0),
      (8.0, 8.0),
      (15.0, 0.0),
      (11.0, -8.0),
    ]) {
      b.fill(
        b.bent(
          (top, high + 1),
          [
            (top + dx * 0.55, high + dy + 7, top + dx, high + dy),
            (top + dx * 0.45, high + dy + 1, top, high - 1.5),
          ],
        )..close(),
        b.near,
      );
    }
  }
}

/// 泰姬瑪哈陵 between its four minarets.
void _tajMahal(SceneBrush b) {
  final w = b.width;
  final x = w - 70;
  void dome(double at, double from, double half, Color color) => b
    ..fill(
      b.bent((at - half * 0.72, from), const [])
        ..cubicTo(
          at - half * 1.5,
          b.ground - from - half * 0.9,
          at - half * 0.5,
          b.ground - from - half * 1.5,
          at,
          b.ground - from - half * 2.2,
        )
        ..cubicTo(
          at + half * 0.5,
          b.ground - from - half * 1.5,
          at + half * 1.5,
          b.ground - from - half * 0.9,
          at + half * 0.72,
          b.ground - from,
        )
        ..close(),
      color,
    )
    ..line(at, from + half * 2, at, from + half * 2.7, half * 0.13, color);
  void minaret(double at, double high, Color color) {
    b
      ..block(at - 2.4, at + 2.4, high, color)
      ..block(at - 3.8, at + 3.8, high * 0.62, color, from: high * 0.62 - 2)
      ..block(at - 3.8, at + 3.8, high + 1.5, color, from: high - 1);
    dome(at, high + 1.5, 3, color);
  }

  b
    ..sun(28, 54, onWide: (131, 70))
    ..hills((0, 12), [(40, 22, 90, 10), (150, 4, w, 14)], b.far);
  minaret(x - 42, 42, b.mid);
  minaret(x + 42, 42, b.mid);
  b.block(x - 27, x + 27, 32, b.near);
  dome(x, 34, 14.5, b.near);
  b.block(x - 10.5, x + 10.5, 37, b.near);
  for (final side in const [-19.0, 19.0]) {
    b.block(x + side - 4.5, x + side + 4.5, 35, b.near);
    dome(x + side, 35, 5, b.near);
  }
  b.block(x - 6.5, x + 6.5, 28, _light, from: 9, round: 6.5);
  for (final side in const [-18.5, 18.5]) {
    b
      ..block(x + side - 3.6, x + side + 3.6, 18, b.mid, from: 9, round: 3.6)
      ..block(x + side - 3.6, x + side + 3.6, 29, b.mid, from: 21, round: 3.6);
  }
  minaret(x - 56, 54, b.near);
  minaret(x + 56, 54, b.near);
  b
    ..block(x - 62, x + 62, 9, b.near)
    ..street(b.near, 4);
}
