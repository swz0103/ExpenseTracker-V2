import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../spacing.dart';
import '../theme.dart';
import 'price_paint.dart';
import 'trend_line.dart' show TrendPoint;

export 'price_paint.dart';

/// What a finger on the chart reads: a day or the buys picked.
typedef PriceFinger<Buy> = ({DateTime? day, List<Buy>? buys});

/// A price over time as a line on the page itself ([PriceLinePainter]) with what
/// it says over it ([reading]): of the whole span, or, while a finger is on
/// it, of the day or the buy under it, right over the finger. A drag reads
/// as it goes and lets go of it at its end; a tap keeps what it reads until
/// the next on the same. Only the reading and the mark of it are painted
/// again, never the line (review 155 R155-2).
class PriceChart<Buy> extends StatelessWidget {
  const PriceChart({
    super.key,
    required this.points,
    required this.written,
    this.guide,
    this.buys = const {},
    required this.color,
    required this.spoken,
    required this.finger,
    required this.reading,
    this.chart = defaultChart,
  });

  /// The prices in whole units of the chart's own, at least two.
  final List<TrendPoint> points;
  final PriceWords written;

  /// A price to see the others by, such as the average cost.
  final PriceGuide? guide;

  /// The buys by the day of the point each is ringed on.
  final Map<DateTime, List<Buy>> buys;
  final Color color;

  /// The line as a screen reader says it.
  final String spoken;
  final ValueNotifier<PriceFinger<Buy>> finger;

  /// What stands over the line for what the finger reads.
  final Widget Function(PriceFinger<Buy> read) reading;

  /// How high the line and what is under it are.
  final double chart;

  static const _nothing = (day: null, buys: null);

  /// How high the reading over the line is, and the two together.
  static double headOf(BuildContext context) => 28 * textGrowth(context);
  static double heightOf(BuildContext context, {double chart = defaultChart}) =>
      headOf(context) + Space.s1 + chart + 30 * (textGrowth(context) - 1);
  static const defaultChart = 208.0;

  /// How far from a buy's ring a finger still reads it.
  static const _reach = 24.0;

  /// What [at], a place on the chart, reads: the nearest buy within
  /// [_reach], or the day nearest in time.
  PriceFinger<Buy> _under(Offset at, List<Offset> places) {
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
  Offset? _placeOf(PriceFinger<Buy> read, List<Offset> places) {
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
    final line = PriceLinePainter(
      points: points,
      written: written,
      guide: guide,
      buys: {
        for (final (i, p) in points.indexed)
          if (buys.containsKey(p.day)) i,
      },
      color: color,
      beside: PriceLinePainter.roomBeside(
        context,
        points,
        written: written,
        guide: guide,
      ),
      growth: textGrowth(context),
    );
    final head = headOf(context);
    final top = head + Space.s1;
    return SizedBox(
      height: heightOf(context, chart: chart),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = Size(box.maxWidth, box.maxHeight - top);
          final places = line.placesIn(size);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(top: top, child: _touched(_drawn(line), places)),
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: ValueListenableBuilder(
                      valueListenable: finger,
                      builder: (context, read, _) => _over(
                        read,
                        _placeOf(read, places)?.translate(0, top),
                        line.plotIn(size).translate(0, top),
                        head,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _drawn(PriceLinePainter line) => Semantics(
    // Read by itself, not in one breath with the words over it.
    container: true,
    image: true,
    label: spoken,
    child: RepaintBoundary(
      child: CustomPaint(size: Size.infinite, painter: line),
    ),
  );

  Widget _touched(Widget child, List<Offset> places) {
    // Heard only when it reads something else.
    void touch(Offset at) => finger.value = _under(at, places);
    void letGo() => finger.value = _nothing;
    // What a tap found read already: tapped again, it is let go.
    PriceFinger<Buy> before = _nothing;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // A screen reader hears the line whole, and each buy in 交易紀錄.
      excludeFromSemantics: true,
      onTapDown: (d) {
        before = finger.value;
        touch(d.localPosition);
      },
      onTapUp: (_) {
        if (finger.value == before) letGo();
      },
      // The page is scrolled, or a drag along the line begins.
      onTapCancel: letGo,
      onHorizontalDragStart: (d) => touch(d.localPosition),
      onHorizontalDragUpdate: (d) => touch(d.localPosition),
      onHorizontalDragEnd: (_) => letGo(),
      child: child,
    );
  }

  /// The finger's mark at [at] and the reading over it, in the [head]; the
  /// span's own reading along the head while nothing is read.
  Widget _over(PriceFinger<Buy> read, Offset? at, Rect plot, double head) =>
      CustomPaint(
        painter: PriceFingerPainter(
          at: at,
          buy: read.buys != null,
          color: color,
          plot: plot,
          top: head,
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: head,
            width: double.infinity,
            child: at == null
                ? reading(_nothing)
                : CustomSingleChildLayout(
                    delegate: _Over(at.dx),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: reading(read),
                    ),
                  ),
          ),
        ),
      );
}

/// Puts its child's middle over [x], as far as it stays whole.
class _Over extends SingleChildLayoutDelegate {
  const _Over(this.x);

  final double x;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) => Offset(
    (x - child.width / 2).clamp(0, math.max(0, size.width - child.width)),
    0,
  );

  @override
  bool shouldRelayout(_Over old) => old.x != x;
}
