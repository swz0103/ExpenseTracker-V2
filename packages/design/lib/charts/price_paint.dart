import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/material.dart';

import '../design_system.dart';
import '../paint.dart';
import '../theme.dart';
import 'trend_line.dart';

/// A price drawn as a dashed line across a [PriceLinePainter]'s, and what
/// it says it is: 均價 937.9.
typedef PriceGuide = ({int value, String words});

/// How a price of a chart is written: [step] is how far apart the round
/// ones beside it are, null for a price of its own, such as the last.
typedef PriceWords = String Function(int price, {int? step});

/// The prices written beside a chart, in its smallest unit, such as a
/// hundredth of a dollar: a whole step apart, one at or under the lowest
/// price shown and one at or over the highest.
@immutable
class PriceScale {
  const PriceScale(this.low, this.high, this.step);

  /// Three to six prices around [values], each a round one: 400, 600, 800.
  factory PriceScale.of(Iterable<int> values) {
    final lowest = values.reduce(math.min);
    final highest = values.reduce(math.max);
    // A price that never moved sits in the middle of a few of its own.
    final span = highest > lowest
        ? highest - lowest
        : math.max(4, highest / 20);
    final part = span / 4;
    final step = _round(part);
    // A little air at both ends, so the line never runs along the last one.
    final low = ((lowest - part * 0.15) / step).floor() * step;
    final high = ((highest + part * 0.15) / step).ceil() * step;
    return PriceScale(math.max(0, low), high, step);
  }

  /// The least of 1, 2, 2.5, 5 and 10 times a power of ten that is at least
  /// [part], and at least the smallest unit.
  static int _round(double part) {
    for (var ten = 1; ; ten *= 10) {
      for (final times in const [1.0, 2.0, 2.5, 5.0]) {
        final step = times * ten;
        if (step >= part && step == step.roundToDouble()) return step.toInt();
      }
    }
  }

  final int low;
  final int high;
  final int step;

  List<int> get prices => [for (var p = low; p <= high; p += step) p];

  /// Where [price] falls in [plot].
  double yOf(num price, Rect plot) =>
      plot.bottom - (price - low) / (high - low) * plot.height;
}

/// A price over time, a holding's closes or a currency's rate, as a line
/// over a wash of its colour: round prices beside it at the right, the
/// last among them on the line's colour; one such as the average cost as a
/// dashed line that says what it is; a hollow gold ring at each buy; the
/// months or days under it.
class PriceLinePainter extends CustomPainter {
  PriceLinePainter({
    required this.points,
    required this.written,
    required this.guide,
    required this.buys,
    required this.color,
    required this.beside,
    required this.growth,
  });

  /// The prices in whole units of the chart's own, such as hundredths of a
  /// dollar.
  final List<TrendPoint> points;

  /// How they are written: a new line of the same [points] is written the
  /// same, so another function alone draws nothing again.
  final PriceWords written;

  /// The dashed line; null for none to draw.
  final PriceGuide? guide;

  /// The points bought at.
  final Set<int> buys;
  final Color color;

  /// Room at the right for the prices ([roomBeside]).
  final double beside;

  /// How much larger than usual the words are.
  final double growth;

  /// What the prices are written in: the last one's [bold].
  static TextStyle _words({bool bold = false}) => TextStyle(
    fontSize: TextSize.caption,
    fontWeight: bold ? FontWeight.w800 : FontWeight.w400,
  );

  /// The room the prices beside [points] take, measured with [context]'s
  /// text size.
  static double roomBeside(
    BuildContext context,
    List<TrendPoint> points, {
    required PriceWords written,
    PriceGuide? guide,
  }) {
    double room(String price, {bool bold = false}) =>
        wordsWidth(context, price, _words(bold: bold));
    final scale = _scaleOf(points, guide);
    return [
          for (final price in scale.prices)
            room(written(price, step: scale.step)),
          room(written(points.last.value), bold: true),
        ].reduce(math.max) +
        2 * _tag.dx +
        _gap;
  }

  /// Between the plot and the last price's ground, and what that ground has
  /// around its words.
  static const _gap = 4.0;
  static const _tag = Offset(5, 2);

  static PriceScale _scaleOf(List<TrendPoint> points, PriceGuide? guide) =>
      PriceScale.of([for (final p in points) p.value, ?guide?.value]);

  /// The rings a buy is drawn as, here and in the key under the chart.
  static Color get buyColor => markOf(Palette.gold);

  /// Where the line goes.
  Rect plotIn(Size size) => Rect.fromLTRB(
    0,
    10 * growth,
    size.width - beside,
    size.height - 20 * growth,
  );

  /// Where each point is drawn, by its day. The first and last keep their
  /// marks whole.
  List<Offset> placesIn(Size size) {
    final plot = plotIn(size);
    final scale = _scaleOf(points, guide);
    return [
      for (final p in points)
        Offset(_xOf(p.day, plot), scale.yOf(p.value, plot)),
    ];
  }

  double _xOf(DateTime day, Rect plot) {
    final first = points.first.day;
    final days = math.max(1, points.last.day.difference(first).inDays);
    return plot.left +
        _end +
        day.difference(first).inDays / days * (plot.width - 2 * _end);
  }

  static const _end = 6.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty || size.isEmpty) return;
    final plot = plotIn(size);
    final scale = _scaleOf(points, guide);
    final at = placesIn(size);
    _prices(canvas, plot, scale, at.last.dy);
    _underneath(canvas, size, plot);
    if (guide case final guide?) {
      _guide(canvas, plot, guide.words, scale.yOf(guide.value, plot), at);
    }
    final line = Path()..moveTo(at.first.dx, at.first.dy);
    for (final p in at.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }
    final under = Path.from(line)
      ..lineTo(at.last.dx, plot.bottom)
      ..lineTo(at.first.dx, plot.bottom)
      ..close();
    canvas
      ..drawPath(
        under,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: 0.22),
              color.withValues(alpha: 0.02),
            ],
          ).createShader(plot),
      )
      ..drawPath(
        line,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    for (final i in buys) {
      paintBuyRing(canvas, at[i]);
    }
    canvas
      ..drawCircle(at.last, 5.5, Paint()..color = AppColors.paper)
      ..drawCircle(at.last, 4, Paint()..color = color);
    _last(canvas, plot, at.last.dy);
  }

  TextStyle _styled(Color color, {bool bold = false}) =>
      _words(bold: bold)
          .copyWith(fontSize: TextSize.caption * growth, color: color);

  /// The round prices, each with a faint line across; one that would touch
  /// the last one's own, at [last], is left to it.
  void _prices(Canvas canvas, Rect plot, PriceScale scale, double last) {
    final rule = Paint()
      ..color = AppColors.line
      ..strokeWidth = 1;
    for (final price in scale.prices) {
      final y = scale.yOf(price, plot);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), rule);
      if ((y - last).abs() < 16 * growth) continue;
      paintText(
        canvas,
        written(price, step: scale.step),
        _styled(AppColors.muted),
        Offset(plot.right + _gap + _tag.dx, y),
        anchor: const Offset(0, 0.5),
      );
    }
  }

  /// The last price on the line's colour, level with the line's end.
  void _last(Canvas canvas, Rect plot, double y) {
    final words = layoutText(
      written(points.last.value),
      _styled(solidInk(color), bold: true),
    );
    final ground = Rect.fromLTWH(
      plot.right + _gap,
      y - words.height / 2 - _tag.dy,
      words.width + 2 * _tag.dx,
      words.height + 2 * _tag.dy,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(ground, Radius.circular(ground.height * 0.35)),
      Paint()..color = solidFill(color),
    );
    words
      ..paint(canvas, ground.topLeft + _tag)
      ..dispose();
  }

  /// The [guide]: dashes across, and what they are where the line is least
  /// in the way.
  void _guide(
    Canvas canvas,
    Rect plot,
    String said,
    double y,
    List<Offset> line,
  ) {
    final dashes = Paint()
      ..color = AppColors.muted
      ..strokeWidth = 1.5;
    for (var x = plot.left; x < plot.right; x += 8) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 4, plot.right), y),
        dashes,
      );
    }
    final words = layoutText(
      said,
      _styled(AppColors.muted).copyWith(fontWeight: FontWeight.w700),
    );
    final size = Size(words.width + 6, words.height + 2);
    final right = plot.right - size.width;
    final places = [
      for (final top in [y - size.height - 2, y + 3])
        if (top >= 0 && top + size.height <= plot.bottom)
          for (final left in [plot.left, right, (plot.left + right) / 2])
            Offset(left, top) & size,
    ];
    if (places.isNotEmpty) {
      // The first of those the fewest points of the line pass through.
      int hits(Rect place) => line.where(place.inflate(3).contains).length;
      final clear = places.reduce((a, b) => hits(b) < hits(a) ? b : a);
      canvas.drawRect(clear, Paint()..color = AppColors.paper);
      words.paint(canvas, clear.topLeft + const Offset(3, 1));
    }
    words.dispose();
  }

  /// The days or months under the line, each kept whole on the plot.
  void _underneath(Canvas canvas, Size size, Rect plot) {
    final marks = TrendPainter(
      points: points,
      color: color,
      textScale: growth,
    ).marked;
    var free = plot.left;
    for (final (day, words) in marks) {
      final painter = layoutText(words, _styled(AppColors.muted));
      final most = math.max(plot.left, plot.right - painter.width);
      final x = clampDouble(
        _xOf(day, plot) - painter.width / 2,
        plot.left,
        most,
      );
      // One that would run into the one before it is left out.
      if (x >= free) {
        painter.paint(canvas, Offset(x, size.height - painter.height));
        free = x + painter.width + 6;
      }
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(PriceLinePainter old) =>
      old.points != points ||
      old.guide != guide ||
      !_same(old.buys, buys) ||
      old.color != color ||
      old.beside != beside ||
      old.growth != growth;

  static bool _same(Set<int> a, Set<int> b) =>
      a.length == b.length && a.containsAll(b);
}

/// A buy on the line at [at]: a ring in gold, hollow, larger under the
/// finger.
void paintBuyRing(Canvas canvas, Offset at, {bool large = false}) {
  final radius = large ? 6.5 : 4.2;
  canvas
    ..drawCircle(at, radius + 1.5, Paint()..color = AppColors.paper)
    ..drawCircle(
      at,
      radius,
      Paint()
        ..color = PriceLinePainter.buyColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = large ? 3 : 2.2,
    );
}

/// Marks what the finger reads: what comes after it steps back, a thin line
/// in the chart's own colour goes up to the reading, and a dot sits on the
/// day, or the ring of a [buy].
class PriceFingerPainter extends CustomPainter {
  PriceFingerPainter({
    required this.at,
    required this.buy,
    required this.color,
    required this.plot,
    required this.top,
  });

  /// Where it is; null while nothing is read.
  final Offset? at;
  final bool buy;
  final Color color;

  /// Where the chart's line goes, and where the reading over it ends.
  final Rect plot;
  final double top;

  @override
  void paint(Canvas canvas, Size size) {
    final at = this.at;
    if (at == null) return;
    canvas
      ..drawRect(
        Rect.fromLTRB(at.dx, plot.top - 4, plot.right, plot.bottom),
        Paint()..color = AppColors.paper.withValues(alpha: 0.62),
      )
      ..drawLine(
        Offset(at.dx, top),
        Offset(at.dx, plot.bottom),
        Paint()
          ..color = color.withValues(alpha: 0.45)
          ..strokeWidth = 1.5,
      );
    if (buy) {
      paintBuyRing(canvas, at, large: true);
      return;
    }
    canvas
      ..drawCircle(at, 6.5, Paint()..color = AppColors.paper)
      ..drawCircle(at, 4.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(PriceFingerPainter old) =>
      old.at != at ||
      old.buy != buy ||
      old.color != color ||
      old.plot != plot ||
      old.top != top;
}
