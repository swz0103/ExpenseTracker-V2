import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'place_colors.dart';

/// What a flag is drawn with, on a square whose side is 1.
final class FlagBrush {
  const FlagBrush(this.canvas);

  final Canvas canvas;

  /// A bar of [color]: from [left] and [top], [width] by [height].
  void bar(double left, double top, double width, double height, Color color) =>
      canvas.drawRect(
        Rect.fromLTWH(left, top, width, height),
        Paint()..color = color,
      );

  void ground(Color color) => bar(0, 0, 1, 1, color);

  /// Bands of the same height, top to bottom, or, [upright], of the same
  /// width, left to right.
  void bands(List<Color> colors, {bool upright = false}) {
    final part = 1 / colors.length;
    for (final (i, color) in colors.indexed) {
      // A hair over the next, or the page shows between them.
      upright
          ? bar(i * part, 0, part + 0.005, 1, color)
          : bar(0, i * part, 1, part + 0.005, color);
    }
  }

  void line(Offset from, Offset to, double width, Color color) =>
      canvas.drawLine(
        from,
        to,
        Paint()
          ..color = color
          ..strokeWidth = width,
      );

  void circle(Offset at, double radius, Color color) =>
      canvas.drawCircle(at, radius, Paint()..color = color);

  void fill(Path path, Color color) =>
      canvas.drawPath(path, Paint()..color = color);

  /// A star of [points] points, each [radius] from [at], turned by [turn];
  /// [inner] is how far in it goes between two of them.
  void star(
    Offset at,
    double radius,
    Color color, {
    int points = 5,
    double inner = 0.40,
    double turn = 0,
  }) {
    fill(
      Path()..addPolygon([
        for (var i = 0; i < points * 2; i++)
          at +
              Offset.fromDirection(
                turn - math.pi / 2 + i * math.pi / points,
                i.isEven ? radius : radius * inner,
              ),
      ], true),
      color,
    );
  }

  /// A crescent: a circle at [at] less one of [bite] moved [aside].
  void moon(
    Offset at,
    double radius,
    Color color, {
    required double bite,
    required double aside,
  }) => fill(
    Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: at, radius: radius)),
      Path()..addOval(
        Rect.fromCircle(center: at.translate(aside, 0), radius: bite),
      ),
    ),
    color,
  );

  /// A triangle from the pole, its point [reach] into the flag.
  void wedge(double reach, Color color) => fill(
    Path()..addPolygon([
      const Offset(0, -0.05),
      Offset(reach, 0.5),
      const Offset(0, 1.05),
    ], true),
    color,
  );

  /// A cross of the north: its upright at [left], each arm [width] thick.
  void cross(double left, double width, Color color) {
    bar(left, 0, width, 1, color);
    bar(0, 0.5 - width / 2, 1, width, color);
  }

  /// The British flag in [box], its lines [weight] times as thick as on a
  /// flag of its own.
  void unionJack(Rect box, double weight) {
    canvas
      ..save()
      ..clipRect(box);
    fill(Path()..addRect(box), FlagColors.blue);
    for (final (width, color) in [
      (0.20, FlagColors.white),
      (0.07, FlagColors.red),
    ]) {
      line(box.topLeft, box.bottomRight, width * weight, color);
      line(box.topRight, box.bottomLeft, width * weight, color);
    }
    for (final (width, color) in [
      (0.32, FlagColors.white),
      (0.19, FlagColors.red),
    ]) {
      line(box.topCenter, box.bottomCenter, width * weight, color);
      line(box.centerLeft, box.centerRight, width * weight, color);
    }
    canvas.restore();
  }

  /// [draw] round [at], turned by [angle].
  void turned(Offset at, double angle, VoidCallback draw) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(angle);
    draw();
    canvas.restore();
  }
}
