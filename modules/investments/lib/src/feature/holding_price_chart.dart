// Exception to file length: one chart's state, its line, the finger's
// reading and the buys on it, which all follow the same closes as they
// load; split, each part would carry the others' state.
import 'dart:math';

import 'package:core/percent/percent.dart' show ratioTenths;
import 'package:core/time/utc_days.dart';
import 'package:flutter/material.dart';

import '../model/words.dart';

import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/paint.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:domain/investments.dart' show PriceHistory, PriceLine;
import 'package:ledger_entries/model.dart' show Entry;

import '../model/investments_book.dart';

/// The holding's daily closes as a line over 1月, 3月, 1年 or 全部, on
/// the page itself, each point placed by its date: the average cost as a
/// dashed line, the buys as dots, today's close and the average named on
/// the right. A finger on the line reads the day and close under it, or,
/// for a month whose days are not yet read, that month's 均價; on a buy,
/// that buy: when, how many at what price, and how it stands now. The
/// closes come from the exchanges through the app's quotes ([InvestmentsBook.prices]), kept on the phone
/// once read.
class HoldingPriceChart extends StatefulWidget {
  const HoldingPriceChart({
    super.key,
    required this.today,
    required this.price,
    required this.prices,
    required this.code,
    required this.average,
    required this.buys,
    required this.record,
    this.hidden = false,
  });

  /// Keeps a fault reading the closes in the app's error log
  /// ([InvestmentsBook.record]).
  final void Function(String what, Object error, [StackTrace? stack]) record;

  /// Whether amounts are dotted (隱藏金額): the book's own direction is
  /// hidden with them. No average cost to set the close against (review
  /// 143 MED-1), no buys on the line to set against today's close, none
  /// to pick, and no key for either (review 146 MED-1); the line and how
  /// far it moved in ink, without a sign, as each holding's move is
  /// (review 146 LOW-1). The closes themselves are the market's, drawn
  /// as ever.
  final bool hidden;

  /// The book's today, the end of every span.
  final DateTime today;

  /// The holding's price as the book has it; null when it has none, and
  /// the last close is named instead.
  final double? price;
  final PriceHistory? prices;
  final String code;
  final double average;
  final List<Entry> buys;

  /// [average] as the chart draws it: none while amounts are hidden.
  double get _average => hidden ? 0 : average;

  @override
  State<HoldingPriceChart> createState() => _PriceChartState();
}

/// The spans the chart offers, shortest first, each with its words; the
/// days each covers are [_PriceChartState._from]'s (review 86, R86-11).
enum _Span {
  month(ChartWords.month),
  quarter(ChartWords.quarter),
  year(ChartWords.year),
  all(ChartWords.all);

  const _Span(this.label);

  final String label;
}

class _PriceChartState extends State<HoldingPriceChart> {
  var _span = _Span.all;
  List<(DateTime, double)>? _closes;

  /// The days of [_closes] that are a month's average, not a close.
  Set<DateTime> _averages = const {};

  /// What the finger reads: the day under it, kept by date while the
  /// line fills, or the buys picked. Only the reading and the line hear
  /// it, so a drag builds nothing else (review 155 R155-2).
  final _finger = ValueNotifier<_Finger>(const (day: null, buy: null));
  DateTime? get _touched => _finger.value.day;
  List<Entry>? get _buy => _finger.value.buy;
  var _loading = false;

  /// Whether the last reading of the closes failed.
  var _failed = false;

  /// The first buy's day, read once for each list of buys (R155-2).
  late var _first = _firstOf(widget.buys);

  static const _gutter = 46.0;
  static const _height = 190.0;

  DateTime? _firstOf(List<Entry> buys) => buys.isEmpty
      ? null
      : buys.map((e) => e.date).reduce((a, b) => a.isBefore(b) ? a : b);

  DateTime get _from {
    final today = widget.today;
    return switch (_span) {
      _Span.month => monthsAfter(today, -1),
      _Span.quarter => monthsAfter(today, -3),
      _Span.year => yearBefore(today),
      _Span.all => _first ?? DateTime.utc(today.year - 1, today.month),
    };
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(HoldingPriceChart old) {
    super.didUpdateWidget(old);
    if (!identical(old.buys, widget.buys)) _first = _firstOf(widget.buys);
  }

  @override
  void dispose() {
    _finger.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final feed = widget.prices;
    if (feed == null) return;
    // A new span clears what the finger read.
    setState(() {
      _loading = true;
      _failed = false;
      _finger.value = (day: null, buy: null);
    });
    final from = _from;
    final asked = ++_asked;
    // The line is drawn as it fills, what is kept first (D137); a range
    // picked since is not drawn over.
    // The month the span starts in keeps its average, drawn at the
    // month's start (review 72 #1).
    final month = monthStart(from);
    void show(PriceLine all, {bool done = false}) {
      if (!mounted || asked != _asked) return;
      setState(() {
        if (done) _loading = false;
        _closes = [
          for (final c in all)
            if (!c.$1.isBefore(all.averages.contains(c.$1) ? month : from)) c,
        ];
        _averages = all.averages;
        // The line filling in keeps what the finger reads: the same day
        // while it is still drawn, and the same buy (review 72 #4).
        final day = _closes!.any((c) => c.$1 == _touched) ? _touched : null;
        // A month's days read move its buys off the average onto their
        // own days: the buy picked is grouped again where it now sits,
        // so no stale group stays picked (review 77, 3).
        var buy = _buy;
        if (buy case final picked?) {
          final days = {for (final c in _closes!) c.$1};
          final at = _dotOf(picked.first, days);
          buy = at == null
              ? null
              : [
                  for (final e in widget.buys)
                    if (_dotOf(e, days) == at) e,
                ];
        }
        _finger.value = (day: day, buy: buy);
      });
    }

    final PriceLine all;
    try {
      all = await feed.history(widget.code, from, onPartial: show);
    } catch (error, stack) {
      // Kept in the app's error log (ErrorLog.record): what was drawn
      // stays, and the chart says it could not read the rest rather than
      // reading on and on.
      widget.record(ChartWords.readingStep, error, stack);
      if (mounted && asked == _asked) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
      return;
    }
    show(all, done: true);
  }

  /// Which [_load] is the latest.
  var _asked = 0;

  String _price(double p) => stockPrice(p);

  /// The point [buy]'s dot sits on: its day's close or, while its month's
  /// days are not read, its average; none off the line (review 74 #3).
  DateTime? _dotOf(Entry buy, Set<DateTime> days) {
    final day = dayOf(buy.date);
    if (day.isBefore(_from)) return null;
    if (days.contains(day)) return day;
    final month = monthStart(day);
    return _averages.contains(month) && days.contains(month) ? month : null;
  }

  /// The line itself, at least two closes: a touch reads the close under
  /// the finger, or a buy within its reach.
  Widget _plot(List<(DateTime, double)> closes, double price) => LayoutBuilder(
    builder: (context, box) {
      final axis = _Axis(closes, box.maxWidth - _gutter);
      final scale = _Scale.of(closes, widget._average, _height);
      final days = {for (final c in closes) c.$1};
      // Buys on one month's average share its point (review 74 #2). None
      // while amounts are hidden: a buy's dot sits on its close, which
      // set against today's tells whether it gained, as the average's
      // line would (review 146 MED-1).
      final buys = <DateTime, List<Entry>>{};
      for (final e in widget.hidden ? const <Entry>[] : widget.buys) {
        if (_dotOf(e, days) case final at?) (buys[at] ??= []).add(e);
      }
      final dots = buys.keys.toSet();
      // Red when the span closed higher than it began, green when lower;
      // ink while amounts are hidden, for the span may be the holding's
      // own since its first buy (review 146 LOW-1).
      final tone = widget.hidden
          ? AppColors.ink
          : AppColors.ofMarket(closes.last.$2 - closes.first.$2);
      void touch(Offset at) {
        // The point nearest the finger in time.
        var i = 0;
        for (var j = 1; j < closes.length; j++) {
          if ((axis.x(closes[j].$1) - at.dx).abs() <
              (axis.x(closes[i].$1) - at.dx).abs()) {
            i = j;
          }
        }
        // A buy within a finger's reach is read as that buy.
        List<Entry>? near;
        var nearest = 24.0;
        for (final (day, close) in closes) {
          final hit = buys[day];
          if (hit == null) continue;
          final d = (Offset(axis.x(day), scale.y(close)) - at).distance;
          if (d < nearest) {
            nearest = d;
            near = hit;
          }
        }
        // Heard only when it reads something else.
        _finger.value = (day: near == null ? closes[i].$1 : null, buy: near);
      }

      return Semantics(
        label: _spoken(closes),
        child: GestureDetector(
          onTapDown: (d) => touch(d.localPosition),
          onHorizontalDragUpdate: (d) => touch(d.localPosition),
          child: ValueListenableBuilder(
            valueListenable: _finger,
            builder: (context, finger, _) => CustomPaint(
              size: Size(box.maxWidth, _height),
              painter: _LinePainter(
                closes: closes,
                axis: axis,
                scale: scale,
                gutter: _gutter,
                average: widget._average,
                price: price,
                buys: dots,
                chosen: switch (finger.buy) {
                  final buy? => _dotOf(buy.first, days),
                  null => null,
                },
                touched: _touchedIn(closes),
                line: markOf(tone),
                fill: tintOf(markOf(tone), 0.25),
                dash: AppColors.investment,
                rule: AppColors.line,
                words: AppColors.muted,
              ),
            ),
          ),
        ),
      );
    },
  );

  /// What a screen reader says of the line over [closes]: the span, its
  /// first and last day, the last close and how far it moved, its size
  /// alone while amounts are hidden, as [_change] shows it.
  String _spoken(List<(DateTime, double)> closes) {
    final (start, first) = closes.first;
    final (end, last) = closes.last;
    final ratio = first > 0 ? (last - first) / first : 0.0;
    return ChartWords.spoken(
      _span.label,
      formatYMd(start),
      formatYMd(end),
      _price(last),
      widget.hidden
          ? tenthsPercent(ratioTenths(ratio).abs())
          : ratioPercent(ratio),
    );
  }

  /// How far the price moved from [from] to [to], in per cent, red up and
  /// green down, after [prefix]; marked rough when [rough]. Its size
  /// alone in ink while amounts are hidden: how a holding moved is the
  /// book's own direction then (review 146 LOW-1).
  Widget _change(double from, double to, String prefix, {bool rough = false}) {
    final up = to >= from;
    final ratio = (to - from) / from;
    final quiet = widget.hidden;
    return Text(
      '$prefix${rough ? ChartWords.roughly : ''}'
      '${quiet ? tenthsPercent(ratioTenths(ratio).abs()) : ratioPercent(ratio)}',
      style: TextStyle(
        fontWeight: FontWeight.w800,
        color: quiet
            ? AppColors.ink
            : up
            ? AppColors.rise
            : AppColors.fall,
      ),
    );
  }

  /// How the buys picked stand now, bought at [paid] a share: the
  /// book's own, so neither its sign nor its colour while amounts are
  /// hidden.
  Widget _stands(double paid, double now, {required bool many}) =>
      _change(paid, now, many ? ChartWords.theseLots : ChartWords.thisLot);

  /// The line above the chart: the touched buy, the touched day's close,
  /// or the span shown, then how far the price moved over it.
  Widget _reading(
    List<Entry>? buys,
    (DateTime, double)? shown,
    double price,
    (DateTime, double)? first,
    (DateTime, double)? last,
  ) {
    final buy = buys?.first;
    final shares = buys?.fold(0, (sum, e) => sum + e.shares) ?? 0;
    final paid = buys?.fold(0, (sum, e) => sum + e.amount) ?? 0;
    final buyPrice = buy == null || shares == 0 ? null : paid / shares;
    final many = buys != null && buys.length > 1;
    // Buys on one real day read that day, not only its month (review 77,
    // 4).
    final oneDay =
        buy != null && buys!.every((e) => dayOf(e.date) == dayOf(buy.date));
    final dots = Shown(widget.hidden);
    final sharesText = dots.shares(shares);
    final fromAverage = first != null && _averages.contains(first.$1);
    final rough = fromAverage || (last != null && _averages.contains(last.$1));
    return Row(
      children: [
        if (buy != null) ...[
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: markOf(AppColors.investment),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: Space.s2),
        ],
        Expanded(
          child: buy != null
              ? Text.rich(
                  TextSpan(
                    text: many
                        ? '${oneDay ? formatYMd(buy.date) : formatYM(buy.date)} '
                              '${ChartWords.boughtMany(buys.length, sharesText)}'
                        : '${formatYMd(buy.date)} '
                              '${ChartWords.bought(sharesText)}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                    children: [
                      if (buyPrice != null)
                        TextSpan(
                          text: '  @ ${dots.orDots(_price(buyPrice))}',
                          style: mutedSmall,
                        ),
                    ],
                  ),
                )
              : Text(
                  shown == null
                      ? (fromAverage
                            ? ChartWords.sinceMonthAverage(formatYM(first.$1))
                            : _span == _Span.all
                            ? ChartWords.sinceFirstBuy
                            : ChartWords.thisSpan)
                      : _averages.contains(shown.$1)
                      ? ChartWords.monthAverage(
                          formatYM(shown.$1),
                          _price(shown.$2),
                        )
                      : '${formatYMd(shown.$1)} '
                            '${ChartWords.close(_price(shown.$2))}',
                  style: mutedSmall,
                ),
        ),
        if (buyPrice != null && buyPrice > 0)
          _stands(buyPrice, price, many: many)
        else if (first != null && last != null && first.$2 > 0)
          _change(first.$2, last.$2, '', rough: rough),
      ],
    );
  }

  /// Where in [closes] the day under the finger is; none off the line.
  int? _touchedIn(List<(DateTime, double)>? closes) =>
      switch (closes?.indexWhere((c) => c.$1 == _touched)) {
        final int i when i >= 0 => i,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final closes = _closes;
    final first = closes == null || closes.isEmpty ? null : closes.first;
    final last = closes == null || closes.isEmpty ? null : closes.last;
    final price = widget.price ?? last?.$2 ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Segments(
          labels: [for (final span in _Span.values) span.label],
          selected: _span.index,
          onChanged: (i) {
            setState(() => _span = _Span.values[i]);
            _load();
          },
        ),
        const SizedBox(height: Space.s2),
        ValueListenableBuilder(
          valueListenable: _finger,
          builder: (context, finger, _) {
            final touched = _touchedIn(closes);
            final shown = touched == null ? null : closes![touched];
            return _reading(finger.buy, shown, price, first, last);
          },
        ),
        const SizedBox(height: Space.s2),
        SizedBox(
          height: _height,
          child: closes == null || closes.length < 2
              ? Center(
                  child: Text(
                    _loading
                        ? ChartWords.reading
                        : _failed
                        ? ChartWords.unreadable
                        : widget.prices != null
                        ? ChartWords.noCloses
                        : ChartWords.offline,
                    style: mutedSmall,
                  ),
                )
              : _plot(closes, price),
        ),
        if (closes != null && closes.length >= 2) ...[
          const SizedBox(height: Space.s1),
          Padding(
            padding: const EdgeInsets.only(right: _gutter),
            child: Row(
              children: [
                for (final (i, label) in _ticks(closes).indexed) ...[
                  if (i > 0) const Spacer(),
                  Text(label, style: mutedTiny),
                ],
              ],
            ),
          ),
        ],
        // No buys and no average while amounts are hidden, so nothing
        // to name (review 146 MED-1).
        if (!widget.hidden) ...[
          const SizedBox(height: Space.s2),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              LegendKey(
                AppColors.investment,
                widget.buys.isEmpty ? ChartWords.bought0 : ChartWords.boughtTap,
              ),
              const LegendKey(
                AppColors.investment,
                ChartWords.average,
                line: true,
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// Three dates under the line: its start, the day halfway in time, and
  /// 現在; years for a long span, month and day for a short one.
  List<String> _ticks(List<(DateTime, double)> closes) {
    final start = closes.first.$1;
    final span = closes.last.$1.difference(start).inDays;
    final middle = start.add(Duration(days: span ~/ 2));
    final long = span > 400;
    String at(DateTime d) => long ? formatYM(d) : formatMd(d);
    return [at(start), at(middle), ChartWords.now];
  }
}

/// What a finger on the chart reads: a day or the buys picked.
typedef _Finger = ({DateTime? day, List<Entry>? buy});

/// Where a day sits across the chart's [width]: by its date, from the
/// first point at the left to the last at the right, so a month drawn as
/// one average takes a month's width, as its days will (review 72 #1).
final class _Axis {
  _Axis(List<(DateTime, double)> closes, this.width)
    : first = closes.first.$1,
      days = max(1, closes.last.$1.difference(closes.first.$1).inDays);

  final DateTime first;
  final int days;
  final double width;

  double x(DateTime day) => day.difference(first).inDays / days * width;
}

/// Where a price sits on the chart: the closes and the average, with a
/// little room above and below.
final class _Scale {
  const _Scale(this.low, this.high, this.height);

  factory _Scale.of(
    List<(DateTime, double)> closes,
    double average,
    double height,
  ) {
    var low = closes.map((c) => c.$2).reduce(min);
    var high = closes.map((c) => c.$2).reduce(max);
    if (average > 0) {
      low = min(low, average);
      high = max(high, average);
    }
    if (high == low) high = low + 1;
    final pad = (high - low) * 0.08;
    return _Scale(low - pad, high + pad, height);
  }

  final double low;
  final double high;
  final double height;

  double y(double v) => height * (1 - (v - low) / (high - low));
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.closes,
    required this.axis,
    required this.scale,
    required this.gutter,
    required this.average,
    required this.price,
    required this.buys,
    required this.chosen,
    required this.touched,
    required this.line,
    required this.fill,
    required this.dash,
    required this.rule,
    required this.words,
  });

  final List<(DateTime, double)> closes;
  final _Axis axis;
  final _Scale scale;
  final double gutter;
  final double average;
  final double price;
  final Set<DateTime> buys;
  final DateTime? chosen;
  final int? touched;
  final Color line;
  final Color fill;
  final Color dash;
  final Color rule;
  final Color words;

  String _label(double v) => priceTick(v);

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width - gutter;
    double x(int i) => axis.x(closes[i].$1);
    final y = scale.y;
    final (:averageAt, :priceAt) = _tagSpots(size.height);
    _paintLevels(canvas, width, [?averageAt, ?priceAt]);
    final path = Path()..moveTo(0, y(closes.first.$2));
    for (var i = 1; i < closes.length; i++) {
      path.lineTo(x(i), y(closes[i].$2));
    }
    final area = Path.from(path)
      ..lineTo(width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(area, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round,
    );
    if (averageAt != null) {
      final ay = y(average);
      final paint = Paint()
        ..color = dash
        ..strokeWidth = 1.4;
      for (var dx = 0.0; dx < width; dx += 10) {
        canvas.drawLine(Offset(dx, ay), Offset(min(dx + 5, width), ay), paint);
      }
      _paintTag(canvas, width, average, averageAt, dash);
    }
    if (priceAt != null) _paintTag(canvas, width, price, priceAt, line);
    for (final (i, (day, close)) in closes.indexed) {
      if (!buys.contains(day)) continue;
      final at = Offset(x(i), y(close));
      if (day == chosen) {
        canvas.drawLine(
          Offset(at.dx, 0),
          Offset(at.dx, size.height),
          Paint()
            ..color = rule
            ..strokeWidth = 1.5,
        );
        canvas.drawCircle(
          at,
          10,
          Paint()..color = dash.withValues(alpha: 0.25),
        );
        canvas.drawCircle(at, 6.5, Paint()..color = dash);
      } else {
        canvas.drawCircle(at, 5, Paint()..color = dash);
      }
    }
    final t = touched;
    if (t != null && t < closes.length) {
      final at = Offset(x(t), y(closes[t].$2));
      canvas.drawLine(
        Offset(at.dx, 0),
        Offset(at.dx, size.height),
        Paint()
          ..color = rule
          ..strokeWidth = 1.5,
      );
      canvas.drawCircle(at, 6, Paint()..color = line);
    }
  }

  /// The height of a price's tag in the gutter.
  static const _tagHeight = 20.0;

  /// Where the average's and the price's tags sit, each on its own line
  /// but apart when the two prices are close, the higher above, so
  /// neither covers the other; within the chart's [height]. Null for one
  /// not drawn.
  ({double? averageAt, double? priceAt}) _tagSpots(double height) {
    final at = average > 0 ? scale.y(average) : null;
    final now = price > 0 ? scale.y(price) : null;
    if (at == null || now == null || (at - now).abs() >= _tagHeight) {
      return (averageAt: at, priceAt: now);
    }
    const half = _tagHeight / 2;
    final middle = ((at + now) / 2).clamp(
      _tagHeight,
      max(_tagHeight, height - _tagHeight),
    );
    final priceAbove = now <= at;
    return (
      averageAt: priceAbove ? middle + half : middle - half,
      priceAt: priceAbove ? middle - half : middle + half,
    );
  }

  /// Three faint levels across the chart's [width], with their prices on
  /// the right, but where a price's tag is ([tagged]).
  void _paintLevels(Canvas canvas, double width, List<double> tagged) {
    final y = scale.y;
    for (var k = 0; k < 3; k++) {
      final v = scale.low + (scale.high - scale.low) * (0.15 + k * 0.35);
      final at = y(v);
      // A level under a price's tag keeps its line, not its words.
      final hidden = tagged.any((t) => (t - at).abs() < 18);
      canvas.drawLine(
        Offset(0, at),
        Offset(width, at),
        Paint()
          ..color = rule
          ..strokeWidth = 1,
      );
      if (hidden) continue;
      final text = layoutText(
        _label(v),
        TextStyle(fontSize: TextSize.tiny, color: words),
      );
      text
        ..paint(canvas, Offset(width + 6, at - text.height / 2))
        ..dispose();
    }
  }

  /// The price [v] on a tag of [color] in the gutter right of [width],
  /// centred [at] down the chart.
  void _paintTag(
    Canvas canvas,
    double width,
    double v,
    double at,
    Color color,
  ) {
    final text = layoutText(
      _label(v),
      TextStyle(
        fontSize: TextSize.tiny,
        fontWeight: FontWeight.w800,
        color: wordsOn(color),
      ),
    );
    final box = RRect.fromRectAndRadius(
      Rect.fromLTWH(width + 2, at - _tagHeight / 2, gutter - 2, _tagHeight),
      const Radius.circular(Radii.small),
    );
    canvas.drawRRect(box, Paint()..color = color);
    text
      ..paint(
        canvas,
        Offset(width + 2 + (gutter - 2 - text.width) / 2, at - text.height / 2),
      )
      ..dispose();
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.closes != closes ||
      old.touched != touched ||
      old.chosen != chosen ||
      old.average != average ||
      old.price != price;
}
