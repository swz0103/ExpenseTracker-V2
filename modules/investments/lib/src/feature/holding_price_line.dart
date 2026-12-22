import 'package:core/money/amount_format.dart' show roundHalfAwayFromZero;
import 'package:design/charts/trend_line.dart';
import 'package:design/design_system.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show Entry;

import '../model/words.dart';

/// What a finger on the chart reads: a day or the buys picked.
typedef PriceFinger = ({DateTime? day, List<Entry>? buys});

/// The closes as a line on the page itself ([TrendLine]): the average cost
/// dashed, a circle at each buy, the last close as a solid dot, the months
/// in faint words under it. A touch or a drag reads the day under the
/// finger, or a buy within its reach, into [finger]; only the mark of what
/// it reads is painted again, never the line (review 155 R155-2).
class HoldingPriceLine extends StatelessWidget {
  const HoldingPriceLine({
    super.key,
    required this.points,
    required this.average,
    required this.buys,
    required this.color,
    required this.spoken,
    required this.finger,
  });

  /// The closes in hundredths of a dollar ([hundredths]), at least two.
  final List<TrendPoint> points;

  /// What a share cost on average; 0 for none to draw.
  final double average;

  /// The buys by the day of the point each is circled on.
  final Map<DateTime, List<Entry>> buys;
  final Color color;

  /// The line as a screen reader says it.
  final String spoken;
  final ValueNotifier<PriceFinger> finger;

  static const height = 180.0;

  /// How far from a buy's circle a finger still reads it.
  static const _reach = 24.0;

  /// [price] as the chart places it: a share price has two decimals at
  /// most.
  static int hundredths(double price) => roundHalfAwayFromZero(price, 2);

  /// What [at], a place on the chart, reads: the nearest buy within
  /// [_reach], or the day nearest in time.
  PriceFinger _under(Offset at, List<Offset> places) {
    var day = 0;
    int? buy;
    var nearest = _reach;
    for (final (i, place) in places.indexed) {
      if ((place.dx - at.dx).abs() < (places[day].dx - at.dx).abs()) day = i;
      if (!buys.containsKey(points[i].day)) continue;
      final far = (place - at).distance;
      if (far < nearest) (nearest, buy) = (far, i);
    }
    return buy == null
        ? (day: points[day].day, buys: null)
        : (day: null, buys: buys[points[buy].day]);
  }

  /// Where what [read] says is on the chart; null for nothing read, or a
  /// day off the line.
  Offset? _placeOf(PriceFinger read, List<Offset> places) {
    final day = switch (read.buys) {
      final picked? =>
        buys.entries
            .where((e) => e.value.any(picked.contains))
            .map((e) => e.key)
            .firstOrNull,
      null => read.day,
    };
    final i = day == null ? -1 : points.indexWhere((p) => p.day == day);
    return i < 0 ? null : places[i];
  }

  @override
  Widget build(BuildContext context) {
    final guide = average > 0 ? hundredths(average) : null;
    final placed = TrendPainter(points: points, color: color, guide: guide);
    return LayoutBuilder(
      builder: (context, box) {
        final places = placed.placesIn(Size(box.maxWidth, height));
        // Heard only when it reads something else.
        void touch(Offset at) => finger.value = _under(at, places);
        return GestureDetector(
          // A screen reader hears the line whole, and each buy in 交易紀錄.
          excludeFromSemantics: true,
          onTapDown: (d) => touch(d.localPosition),
          onHorizontalDragUpdate: (d) => touch(d.localPosition),
          child: Stack(
            children: [
              // Read by itself, not in one breath with the line over it.
              Semantics(
                container: true,
                child: RepaintBoundary(
                  child: TrendLine(
                    points: points,
                    color: color,
                    spoken: spoken,
                    guide: guide,
                    marks: {
                      for (final (i, p) in points.indexed)
                        if (buys.containsKey(p.day)) i,
                    },
                    height: height,
                  ),
                ),
              ),
              Positioned.fill(
                child: RepaintBoundary(
                  child: ValueListenableBuilder(
                    valueListenable: finger,
                    builder: (context, read, _) => CustomPaint(
                      painter: PriceFingerPainter(
                        at: _placeOf(read, places),
                        buy: read.buys != null,
                        color: color,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Marks what the finger reads: a thin line down the chart through it and
/// a dot, larger and with a halo on a [buy].
class PriceFingerPainter extends CustomPainter {
  PriceFingerPainter({
    required this.at,
    required this.buy,
    required this.color,
  });

  /// Where it is; null while nothing is read.
  final Offset? at;
  final bool buy;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final at = this.at;
    if (at == null) return;
    canvas.drawLine(
      Offset(at.dx, 0),
      Offset(at.dx, size.height),
      Paint()
        ..color = AppColors.faint
        ..strokeWidth = 1.5,
    );
    if (buy) {
      canvas.drawCircle(at, 11, Paint()..color = color.withValues(alpha: 0.25));
    }
    canvas.drawCircle(at, buy ? 6.5 : 5.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(PriceFingerPainter old) =>
      old.at != at || old.buy != buy || old.color != color;
}

/// What the chart's marks are, drawn as the chart draws them: the average
/// cost's dashes, a buy's circle and the last close's dot; then [range],
/// the highest and lowest price shown, if given. For the eye alone: a
/// screen reader hears the range with the line.
class HoldingPriceLegend extends StatelessWidget {
  const HoldingPriceLegend({
    super.key,
    required this.color,
    required this.average,
    required this.buys,
    required this.last,
    required this.range,
  });

  /// The line's colour, its circles' and its dot's.
  final Color color;

  /// Whether the average cost and any buy are on the chart: neither is
  /// while amounts are hidden.
  final bool average;
  final bool buys;

  /// What the last dot is: 現價, or the last close when the price is
  /// another (typed by hand).
  final String last;
  final String? range;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Wrap(
      spacing: Space.s4,
      runSpacing: Space.s1,
      alignment: WrapAlignment.center,
      children: [
        if (average) _key(_Mark.dashes, AppColors.muted, ChartWords.average),
        if (buys) _key(_Mark.circle, color, ChartWords.boughtTap),
        _key(_Mark.dot, color, last),
        if (range case final range?)
          KeepFigures(child: Text(range, style: mutedSmall)),
      ],
    ),
  );

  static Widget _key(_Mark mark, Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      CustomPaint(size: mark.size, painter: _MarkPainter(mark, color)),
      const SizedBox(width: Space.s1),
      Flexible(child: Text(label, style: mutedSmall)),
    ],
  );
}

enum _Mark {
  dashes(Size(16, 10)),
  circle(Size(10, 10)),
  dot(Size(10, 10));

  const _Mark(this.size);

  final Size size;
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.mark, this.color);

  final _Mark mark;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.center(Offset.zero);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    switch (mark) {
      case _Mark.dashes:
        for (var x = 0.0; x < size.width; x += 6) {
          canvas.drawLine(
            Offset(x, middle.dy),
            Offset(x + 4, middle.dy),
            paint,
          );
        }
      case _Mark.circle:
        canvas.drawCircle(middle, 4, paint..style = PaintingStyle.stroke);
      case _Mark.dot:
        canvas.drawCircle(middle, 4, paint);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.mark != mark || old.color != color;
}
