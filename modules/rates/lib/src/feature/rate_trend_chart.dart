import 'dart:math' as math;

import 'package:design/charts/price_chart.dart';
import 'package:design/charts/price_pill.dart';
import 'package:design/charts/trend_line.dart' show TrendPoint;
import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/rate_line.dart';
import '../model/words.dart';

/// What a currency was worth over the last year, or a shorter span of it
/// picked under the line. A finger on the line reads the day under it,
/// against the last.
class RateTrendChart extends StatefulWidget {
  const RateTrendChart({super.key, required this.year});

  /// The whole year, at least two days of it.
  final RateLine year;

  /// How high the line is: it has the page to itself.
  static const _chart = 262.0;

  /// How high the line and what stands over it are.
  static double heightOf(BuildContext context) =>
      PriceChart.heightOf(context, chart: _chart);

  @override
  State<RateTrendChart> createState() => _RateTrendChartState();
}

class _RateTrendChartState extends State<RateTrendChart> {
  var _span = RateSpan.year;

  /// The days of [_span], and as the line is drawn from them: the same
  /// list until another is picked, so a rebuild paints nothing again.
  late RateLine _line;
  late RateScale _scale;
  late List<TrendPoint> _points;

  static const _nothing = (day: null, buys: null);
  final _finger = ValueNotifier<PriceFinger<Never>>(_nothing);

  @override
  void initState() {
    super.initState();
    _draw();
  }

  @override
  void didUpdateWidget(RateTrendChart old) {
    super.didUpdateWidget(old);
    if (!identical(old.year, widget.year)) _draw();
  }

  @override
  void dispose() {
    _finger.dispose();
    super.dispose();
  }

  void _draw() {
    final over = widget.year.over(_span);
    // A span with a day or none, after a long gap, shows the whole.
    _line = over.days.length < 2 ? widget.year : over;
    _scale = RateScale.of(_line.last);
    _points = [
      for (final (day, worth) in _line.days)
        (day: day, value: _scale.placed(worth)),
    ];
    _finger.value = _nothing;
  }

  String _written(int placed, {int? step}) =>
      RateLineWords.written(placed, _scale, step: step);

  String get _spoken {
    final rates = _points.map((p) => p.value);
    return RateLineWords.spoken(
      span: _span,
      from: formatYMd(_points.first.day),
      to: formatYMd(_points.last.day),
      move: RateLineWords.move(_line.move),
      high: _written(rates.reduce(math.max)),
      low: _written(rates.reduce(math.min)),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PriceChart<Never>(
        points: _points,
        written: _written,
        color: AppColors.accent,
        spoken: _spoken,
        finger: _finger,
        reading: _reading,
        chart: RateTrendChart._chart,
      ),
      const SizedBox(height: Space.s3),
      Segments(
        labels: [for (final span in RateSpan.values) RateLineWords.span(span)],
        selected: _span.index,
        onChanged: (i) => setState(() {
          _span = RateSpan.values[i];
          _draw();
        }),
      ),
    ],
  );

  /// The span and how far the rate moved over it; or the day the finger is
  /// on.
  Widget _reading(PriceFinger<Never> read) {
    final day = read.day;
    final worth = _line.on(day);
    if (day == null || worth == null) {
      return Row(
        children: [
          Expanded(
            child: OneLine(RateLineWords.past(_span), style: mutedSmall),
          ),
          Text(
            RateLineWords.move(_line.move),
            style: TextStyle(
              fontSize: TextSize.title,
              fontWeight: FontWeight.w800,
              color: AppColors.ofMarket(_line.move),
            ),
          ),
        ],
      );
    }
    return PricePill(
      when: formatYMd(day),
      price: RateWords.rate(worth, _scale),
      more: RateLineWords.toNow(worth / _line.last - 1),
      color: AppColors.accent,
    );
  }
}
