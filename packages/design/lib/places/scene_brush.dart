import 'dart:ui' show Tangent;

import 'package:flutter/painting.dart';

import 'place_colors.dart';

/// What a place's postcard is drawn with: a picture [width] wide standing
/// on the ground at [ground], in the [colors] of its light. Heights are
/// given from the ground up, places across from the left.
final class SceneBrush {
  const SceneBrush(
    this.canvas, {
    required this.width,
    required this.ground,
    required this.colors,
    required this.wide,
  });

  final Canvas canvas;
  final double width;
  final double ground;
  final SceneColors colors;

  /// Whether the picture is the head of a page rather than a card: there
  /// is room for more than the place itself, and what is written stands at
  /// the left ([clear]), so the place stands at the right.
  final bool wide;

  /// The words' own sky on a [wide] picture: as far across, nothing stands
  /// higher than this.
  static const clear = (across: 77.0, high: 38.0);

  Color get far => colors.far;
  Color get mid => colors.mid;
  Color get near => colors.near;
  static const Color light = SceneColors.light;
  static const Color snow = SceneColors.snow;

  Offset at(double x, double high) => Offset(x, ground - high);

  void fill(Path path, Color color) =>
      canvas.drawPath(path, Paint()..color = color);

  /// A line of [width] along [path], its ends round unless [flat].
  void along(Path path, double width, Color color, {bool flat = false}) =>
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = flat ? StrokeCap.butt : StrokeCap.round,
      );

  void line(
    double x,
    double high,
    double toX,
    double toHigh,
    double width,
    Color color,
  ) => canvas.drawLine(
    at(x, high),
    at(toX, toHigh),
    Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round,
  );

  /// The sun, [half] wide each way; on a [wide] picture at [onWide], out
  /// of the words' way.
  void sun(
    double x,
    double high, {
    double half = 11,
    (double, double)? onWide,
  }) {
    final (across, up) = wide ? onWide ?? (x, high) : (x, high);
    circle(across, up, half, light);
  }

  void circle(double x, double high, double radius, Color color) =>
      canvas.drawCircle(at(x, high), radius, Paint()..color = color);

  /// A shape through [corners], each a place across and a height.
  void shape(List<(double, double)> corners, Color color) => fill(
    Path()..addPolygon([for (final (x, high) in corners) at(x, high)], true),
    color,
  );

  /// A block from [left] to [right], between two heights; its top corners
  /// [round].
  void block(
    double left,
    double right,
    double high,
    Color color, {
    double from = -1,
    double round = 0,
  }) => canvas.drawRRect(
    RRect.fromRectAndCorners(
      Rect.fromPoints(at(left, high), at(right, from)),
      topLeft: Radius.circular(round),
      topRight: Radius.circular(round),
    ),
    Paint()..color = color,
  );

  /// Buildings far off, each its left side, height and width.
  void skyline(List<(double, double, double)> buildings) {
    for (final (x, high, wide) in buildings) {
      block(x, x + wide, high, far, round: 1.5);
    }
  }

  /// A path from [start], bent through each of [to]: the point it
  /// leans to, then the one it comes to.
  Path bent((double, double) start, List<(double, double, double, double)> to) {
    final first = at(start.$1, start.$2);
    final path = Path()..moveTo(first.dx, first.dy);
    for (final (leanX, leanHigh, x, high) in to) {
      final lean = at(leanX, leanHigh);
      final end = at(x, high);
      path.quadraticBezierTo(lean.dx, lean.dy, end.dx, end.dy);
    }
    return path;
  }

  /// Hills: what is under a [bent] line, down to the ground.
  void hills(
    (double, double) start,
    List<(double, double, double, double)> to,
    Color color,
  ) => fill(
    bent(start, to)
      ..lineTo(to.last.$3, ground)
      ..lineTo(start.$1, ground)
      ..close(),
    color,
  );

  /// Water [high] over the foot of the picture, a little moved.
  void water(Color color, [double high = 9]) => hills(
    (0, high),
    [
      (width * 0.25, high + 3, width * 0.5, high),
      (width * 0.75, high - 3, width, high),
    ],
    color,
  );

  /// The street at the foot of the picture.
  void street(Color color, [double high = 5]) => block(0, width, high, color);

  /// A fir at [x], of three boughs.
  void fir(double x, double high, {double from = 5}) {
    for (var i = 0; i < 3; i++) {
      final top = from + high * (1 - i * 0.27);
      final wide = high * (0.13 + i * 0.09);
      shape([
        (x, top),
        (x + wide, top - high * 0.42),
        (x - wide, top - high * 0.42),
      ], near);
    }
  }

  /// A boat under two sails, in the light.
  void boat(double x, double high, {double long = 30}) {
    final half = long / 2;
    shape([
      (x - half, high),
      (x + half, high),
      (x + half * 0.67, high - 7.5),
      (x - half * 0.73, high - 7.5),
    ], light);
    for (final (from, tall, wide) in const [
      (-9.5, 18.0, 9.0),
      (2.0, 24.0, 10.5),
    ]) {
      final foot = at(x + from, high + 2);
      fill(
        Path()
          ..moveTo(foot.dx, foot.dy)
          ..lineTo(foot.dx, foot.dy - tall)
          ..quadraticBezierTo(
            foot.dx + wide * 1.35,
            foot.dy - tall * 0.7,
            foot.dx + wide,
            foot.dy,
          )
          ..close(),
        light,
      );
    }
  }

  /// Draws [what] of what lies inside [mountain] only: its snow.
  void inside(Path mountain, VoidCallback what) {
    canvas
      ..save()
      ..clipPath(mountain);
    what();
    canvas.restore();
  }

  /// Every [step] along [path], where it is.
  Iterable<Offset> steps(Path path, double step) sync* {
    for (final metric in path.computeMetrics()) {
      for (var d = 2.0; d < metric.length; d += step) {
        if (metric.getTangentForOffset(d) case final Tangent t?) {
          yield t.position;
        }
      }
    }
  }
}
