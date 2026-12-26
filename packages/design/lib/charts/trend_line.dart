import 'dart:math' as math;

import 'package:core/time/utc_days.dart' show monthStart;
import 'package:flutter/material.dart';

import '../display/amount.dart';
import '../display/date.dart' show formatMd;
import '../paint.dart';
import '../theme.dart';

/// One point of a [TrendLine]: a day and its value, such as a balance in
/// minor units.
typedef TrendPoint = ({DateTime day, int value});

/// Where a [TrendLine]'s values sit: the lowest and highest the chart
/// shows, and the grid lines between them.
@immutable
class TrendScale {
  const TrendScale(this.low, this.high, this.grid);

  /// Takes in every one of [values], with room around them; on a [step]
  /// grid (每 5 萬) the ends are whole steps, otherwise a tenth of the
  /// span is added at each end. A flat line sits in the middle.
  factory TrendScale.of(Iterable<int> values, {int? step}) {
    if (values.isEmpty) return const TrendScale(0, 1, []);
    var low = values.reduce(math.min);
    var high = values.reduce(math.max);
    if (step != null && step > 0) {
      low = _floorTo(low, step);
      high = _ceilTo(high, step);
      if (high == low) high += step;
      return TrendScale(low, high, [for (var v = low; v <= high; v += step) v]);
    }
    if (high == low) {
      final room = math.max(1, (high.abs() / 10).round());
      return TrendScale(low - room, high + room, const []);
    }
    final room = ((high - low) / 10).ceil();
    return TrendScale(low - room, high + room, const []);
  }

  final int low;
  final int high;

  /// The values a grid line is drawn at, low to high.
  final List<int> grid;

  /// Where [value] falls between [top] and [bottom].
  double yOf(int value, double top, double bottom) =>
      bottom - (value - low) / (high - low) * (bottom - top);

  static int _floorTo(int v, int step) => (v / step).floor() * step;
  static int _ceilTo(int v, int step) => (v / step).ceil() * step;
}

/// A value over time as one line (淨資產, 帳戶餘額, 股價): the line in
/// [color] over a light area of it, the last point (today) as a solid
/// dot, and the first day of each month marked under it in faint words.
///
/// [step] draws grid lines at whole steps with their values on the left
/// (每 5 萬, written short: 5萬); [goal] a dashed line in [color] (the
/// next milestone); [guide] a dashed grey line (均價); [marks] circles
/// the points at those indexes (買進). While [hidden] the values on the
/// left are left off, the line still drawn.
///
/// To a screen reader the chart is one image read as [spoken], a sentence
/// the page writes (from where to where, highest and lowest).
class TrendLine extends StatelessWidget {
  const TrendLine({
    super.key,
    required this.points,
    required this.color,
    required this.spoken,
    this.step,
    this.goal,
    this.guide,
    this.marks = const {},
    this.hidden = false,
    this.height = 180,
  });

  final List<TrendPoint> points;
  final Color color;
  final String spoken;
  final int? step;
  final int? goal;
  final int? guide;
  final Set<int> marks;
  final bool hidden;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: spoken,
    excludeSemantics: true,
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: TrendPainter(
          points: points,
          color: color,
          step: step,
          goal: goal,
          guide: guide,
          marks: marks,
          hidden: hidden,
          textScale: textGrowth(context),
        ),
      ),
    ),
  );
}

/// What [TrendLine] paints.
class TrendPainter extends CustomPainter {
  TrendPainter({
    required this.points,
    required this.color,
    this.step,
    this.goal,
    this.guide,
    this.marks = const {},
    this.hidden = false,
    this.textScale = 1,
  });

  final List<TrendPoint> points;
  final Color color;
  final int? step;
  final int? goal;
  final int? guide;
  final Set<int> marks;
  final bool hidden;
  final double textScale;

  /// Room under the line for the months.
  static const _axis = 18.0;

  /// Room on the left for the grid's values, more of it when the text is
  /// larger, or 100萬 would lose its unit.
  double get _values => 46 * textScale.clamp(1, 1.5);

  TrendScale get scale => TrendScale.of([
    for (final p in points) p.value,
    ?goal,
    ?guide,
  ], step: step);

  /// The chart's area: where the line goes.
  Rect plotIn(Size size) => Rect.fromLTRB(
    step != null && !hidden ? _values : 0,
    6,
    size.width - 6,
    size.height - _axis,
  );

  /// Where each point is drawn, by its day: the first on the left edge,
  /// the last on the right.
  List<Offset> placesIn(Size size) {
    if (points.isEmpty) return const [];
    final plot = plotIn(size);
    final s = scale;
    final first = points.first.day;
    final days = math.max(1, points.last.day.difference(first).inDays);
    return [
      for (final p in points)
        Offset(
          points.length == 1
              ? plot.right
              : plot.left + p.day.difference(first).inDays / days * plot.width,
          s.yOf(p.value, plot.top, plot.bottom),
        ),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty || size.isEmpty) return;
    final plot = plotIn(size);
    final s = scale;
    final small = TextStyle(
      fontSize: TextSize.caption * textScale,
      color: AppColors.hint,
    );
    final rule = Paint()
      ..color = AppColors.line
      ..strokeWidth = 1;
    // At most five values are written, the top one always; every line
    // is drawn.
    final every = (s.grid.length / 5).ceil().clamp(1, s.grid.length + 1);
    for (final (i, v) in s.grid.indexed) {
      final y = s.yOf(v, plot.top, plot.bottom);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), rule);
      if (!hidden && (s.grid.length - 1 - i) % every == 0) {
        paintText(
          canvas,
          shortAmount(v),
          small,
          Offset(plot.left - 4, y),
          anchor: const Offset(1, 0.5),
          maxWidth: _values - 4,
        );
      }
    }
    if (_short) {
      _days(canvas, size, plot, small);
    } else {
      _months(canvas, size, plot, small);
    }

    final at = placesIn(size);
    final line = Path()..moveTo(at.first.dx, at.first.dy);
    for (final p in at.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }
    final area = Path.from(line)
      ..lineTo(at.last.dx, plot.bottom)
      ..lineTo(at.first.dx, plot.bottom)
      ..close();
    canvas.drawPath(area, Paint()..color = color.withValues(alpha: 0.12));

    if (guide case final g?) {
      _dashed(canvas, plot, s.yOf(g, plot.top, plot.bottom), AppColors.muted);
    }
    if (goal case final g?) {
      _dashed(canvas, plot, s.yOf(g, plot.top, plot.bottom), color);
    }

    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    for (final i in marks) {
      if (i < 0 || i >= at.length) continue;
      canvas
        ..drawCircle(at[i], 4.5, Paint()..color = AppColors.paper)
        ..drawCircle(
          at[i],
          4.5,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
    }
    canvas
      ..drawCircle(at.last, 6, Paint()..color = AppColors.paper)
      ..drawCircle(at.last, 4.5, Paint()..color = color);
  }

  /// Under this many days a line may hold one month's start, or none: its
  /// days are marked instead.
  static const _fewDays = 62;

  bool get _short =>
      points.last.day.difference(points.first.day).inDays < _fewDays;

  /// What a line is marked at under it, a day or a month's start each, and
  /// its words.
  List<(DateTime, String)> get marked => _short
      ? [for (final day in markedDays) (day, formatMd(day))]
      : [for (final start in markedMonths) (start, _month(start))];

  /// 「10月」, a January as its year.
  static String _month(DateTime start) =>
      start.month == 1 ? '${start.year}' : '${start.month}月';

  /// The days a short line is marked at under it, evenly from its first
  /// to its last: 9/4, 9/14, 9/24, 10/4; three when the text is large.
  List<DateTime> get markedDays {
    final first = points.first.day;
    final days = points.last.day.difference(first).inDays;
    final parts = math.min(days, textScale > 1.5 ? 2 : 3);
    return [
      for (var i = 0; i <= parts; i++)
        first.add(Duration(days: parts == 0 ? 0 : (days * i / parts).round())),
    ];
  }

  void _days(Canvas canvas, Size size, Rect plot, TextStyle style) {
    final first = points.first.day;
    final days = math.max(1, points.last.day.difference(first).inDays);
    // Half of the widest, 12/31, so the ends' words stay on the chart.
    final half = TextSize.caption * textScale * 1.4;
    for (final day in markedDays) {
      final x = plot.left + day.difference(first).inDays / days * plot.width;
      paintText(
        canvas,
        formatMd(day),
        style,
        Offset(
          x.clamp(plot.left + half, size.width - half),
          size.height - _axis / 2,
        ),
      );
    }
  }

  /// Over this many months a line is marked at its years alone.
  static const _manyMonths = 24;

  /// The months a longer line is marked at: the first day of each in the
  /// range, every second or third when there are many. Over
  /// [_manyMonths], the starts of the years (2024, 2025): every twelfth
  /// month would read 4月 each time, and say no year.
  List<DateTime> get markedMonths {
    final first = points.first.day;
    final last = points.last.day;
    final starts = <DateTime>[];
    var m = monthStart(first, first.day == 1 ? 0 : 1);
    while (!m.isAfter(last)) {
      starts.add(m);
      m = monthStart(m, 1);
    }
    final marked = starts.length > _manyMonths
        ? [
            for (final start in starts)
              if (start.month == 1) start,
          ]
        : starts;
    // Fewer with larger text, whose words would touch.
    final most = textScale > 1.2 ? 4 : 6;
    final every = math.max(1, (marked.length / most).ceil());
    return [
      for (final (i, start) in marked.indexed)
        if (i % every == 0) start,
    ];
  }

  /// [markedMonths] under the line.
  void _months(Canvas canvas, Size size, Rect plot, TextStyle style) {
    final first = points.first.day;
    final days = math.max(1, points.last.day.difference(first).inDays);
    for (final start in markedMonths) {
      final x = (plot.left + start.difference(first).inDays / days * plot.width)
          .clamp(plot.left + 12, size.width - 14);
      paintText(
        canvas,
        _month(start),
        style,
        Offset(x, size.height - _axis / 2),
      );
    }
  }

  void _dashed(Canvas canvas, Rect plot, double y, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    for (var x = plot.left; x < plot.right; x += 8) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 4, plot.right), y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(TrendPainter old) =>
      old.points != points ||
      old.color != color ||
      old.step != step ||
      old.goal != goal ||
      old.guide != guide ||
      old.marks != marks ||
      old.hidden != hidden ||
      old.textScale != textScale;
}
