import 'dart:math' as math;

import 'package:core/money/amount_format.dart' show roundHalfAwayFromZero;
import 'package:core/percent/percent.dart' show ratioTenths;
import 'package:core/time/utc_days.dart';
import 'package:design/charts/price_chart.dart';
import 'package:design/charts/trend_line.dart' show TrendPoint;
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:domain/investments.dart'
    show PriceHistory, PriceLine, PricedSplit, splitAdjusted;
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show Entry;

import '../model/investments_book.dart';
import '../model/words.dart';
import 'holding_price_legend.dart';
import 'holding_price_reading.dart';

/// The holding's daily closes as a line over 1月, 3月, 6月, 1年 or 全部, on
/// the page itself, each point placed by its date, round prices beside it:
/// the average cost as a dashed line, the buys as gold rings, the last close
/// as a dot with its price. A finger on the line reads the day and close
/// under it, or, for a month whose days are not yet read, that month's 均價,
/// against the average cost; on a buy, that buy: when, how many at what
/// price. The closes come from the
/// exchanges through the app's quotes ([InvestmentsBook.prices]), kept on
/// the phone once read.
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
    this.reshapedBy,
    this.under,
    this.hidden = false,
  });

  /// Keeps a fault reading the closes in the app's error log
  /// ([InvestmentsBook.record]).
  final void Function(String what, Object error, [StackTrace? stack]) record;

  /// How many times the book multiplied the shares after a day
  /// ([InvestmentsBook.reshapedBy]); null for none.
  final double? Function(DateTime day)? reshapedBy;

  /// What is shown under the line, given the closes as the exchanges have
  /// them and the splits read off them; null for nothing.
  final Widget? Function(PriceLine closes, List<PricedSplit> splits)? under;

  /// Whether amounts are dotted (隱藏金額): the book's own direction is
  /// hidden with them. No average cost to set the close against,
  /// no buys on the line to set against today's close, none
  /// to pick, and no key for either; the line and how
  /// far it moved in ink, without a sign, as each holding's move is.
  /// The closes themselves are the market's, drawn
  /// as ever.
  final bool hidden;

  /// The book's today, the end of every span.
  final DateTime today;

  /// The holding's price as the book has it; null when it has none, and
  /// the last close stands for it.
  final double? price;
  final PriceHistory? prices;
  final String code;
  final double average;
  final List<Entry> buys;

  @override
  State<HoldingPriceChart> createState() => _PriceChartState();
}

/// The spans the chart offers, shortest first, each with its words; the
/// days each covers are [_PriceChartState._from]'s.
enum _Span {
  month(ChartWords.month),
  quarter(ChartWords.quarter),
  halfYear(ChartWords.halfYear),
  year(ChartWords.year),
  all(ChartWords.all);

  const _Span(this.label);

  final String label;
}

class _PriceChartState extends State<HoldingPriceChart> {
  var _span = _Span.all;
  List<(DateTime, double)>? _closes;

  /// [_closes] as the line is drawn from them, worked out as they come:
  /// the same list until they change, so a rebuild paints nothing again.
  List<TrendPoint> _points = const [];

  /// The days of [_closes] that are a month's average, not a close.
  Set<DateTime> _averages = const {};

  /// The closes as the exchanges have them, and the splits read off them.
  PriceLine _asClosed = PriceLine.none;
  List<PricedSplit> _splits = const [];

  /// What the finger reads: the day under it, kept by date while the
  /// line fills, or the buys picked. Only the reading and the mark on the
  /// line hear it, so a drag builds nothing else.
  final _finger = ValueNotifier<PriceFinger<Entry>>(const (
    day: null,
    buys: null,
  ));
  var _loading = false;

  /// Whether the last reading of the closes failed.
  var _failed = false;

  /// The first buy's day, read once for each list of buys.
  late var _first = _firstOf(widget.buys);

  /// The buys by the point each is circled on.
  var _circled = const <DateTime, List<Entry>>{};

  DateTime? _firstOf(List<Entry> buys) => buys.isEmpty
      ? null
      : buys.map((e) => e.date).reduce((a, b) => a.isBefore(b) ? a : b);

  DateTime get _from {
    final today = widget.today;
    return switch (_span) {
      _Span.month => monthsAfter(today, -1),
      _Span.quarter => monthsAfter(today, -3),
      _Span.halfYear => monthsAfter(today, -6),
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
    if (!identical(old.buys, widget.buys) || old.hidden != widget.hidden) {
      _circled = _circles();
    }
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
      _finger.value = (day: null, buys: null);
    });
    final from = _from;
    final asked = ++_asked;
    // The line is drawn as it fills, what is kept first; a range
    // picked since is not drawn over.
    void show(PriceLine all, {bool done = false}) {
      if (!mounted || asked != _asked) return;
      setState(() {
        if (done) _loading = false;
        _keep(all, from);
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

  /// How many times the book multiplied the shares after [after] up to
  /// [to].
  double _multiplied(DateTime after, DateTime to) =>
      (widget.reshapedBy?.call(after) ?? 1) /
      (widget.reshapedBy?.call(to) ?? 1);

  /// Which [_load] is the latest.
  var _asked = 0;

  /// Takes the closes of [all] since [from] as the line's. The month the
  /// span starts in keeps its average, drawn at the month's start.
  void _keep(PriceLine all, DateTime from) {
    final month = monthStart(from);
    final closes = splitAdjusted(
      PriceLine([
        for (final c in all)
          if (!c.$1.isBefore(all.averages.contains(c.$1) ? month : from)) c,
      ], averages: all.averages),
      booked: _multiplied,
    );
    _closes = closes;
    _averages = all.averages;
    _asClosed = all;
    _splits = closes.splits;
    _points = [
      for (final (day, close) in closes) (day: day, value: _hundredths(close)),
    ];
    _circled = _circles();
    // The line filling in keeps what the finger reads: the same day while
    // it is still drawn, and the same buy. A month's days
    // read move its buys off the average onto their own days: the buy
    // picked is grouped again where it now sits, so no stale group stays
    // picked.
    final (:day, :buys) = _finger.value;
    _finger.value = (
      day: closes.any((c) => c.$1 == day) ? day : null,
      buys: buys == null
          ? null
          : _circled.values.where((on) => on.contains(buys.first)).firstOrNull,
    );
  }

  /// The buys by the point each is circled on: its day's close or, while
  /// its month's days are not read, its average; one off the line has none,
  /// and those on one month's average share its point.
  /// None while amounts are hidden: a buy's circle sits on
  /// its close, which set against today's tells whether it gained, as the
  /// average's line would.
  Map<DateTime, List<Entry>> _circles() {
    if (widget.hidden) return const {};
    final from = _from;
    final days = {for (final p in _points) p.day};
    final circled = <DateTime, List<Entry>>{};
    for (final e in widget.buys) {
      final day = dayOf(e.date);
      if (day.isBefore(from)) continue;
      final month = monthStart(day);
      final at = days.contains(day)
          ? day
          : _averages.contains(month) && days.contains(month)
          ? month
          : null;
      if (at != null) (circled[at] ??= []).add(e);
    }
    return circled;
  }

  /// What a screen reader says of the line over [closes]: the span, its
  /// first and last day, the last close and how far it moved, its size
  /// alone while amounts are hidden, as the reading shows it; then its
  /// [range].
  String _spoken(List<(DateTime, double)> closes, String? range) {
    final (start, first) = closes.first;
    final (end, last) = closes.last;
    final ratio = first > 0 ? (last - first) / first : 0.0;
    return ChartWords.spoken(
      _span.label,
      formatYMd(start),
      formatYMd(end),
      stockPrice(last),
      _loading
          ? null
          : widget.hidden
          ? tenthsPercent(ratioTenths(ratio).abs())
          : ratioPercent(ratio),
      range,
    );
  }

  /// The highest and lowest price of [closes], marked rough when one of
  /// their points is a month's average; null while amounts are hidden, for
  /// the lowest since the first buy may be near what the shares cost.
  String? _range(List<(DateTime, double)> closes) {
    if (widget.hidden) return null;
    final prices = closes.map((c) => c.$2);
    final rough = closes.any((c) => _averages.contains(c.$1));
    return ChartWords.range(
      stockPrice(prices.reduce(math.max)),
      stockPrice(prices.reduce(math.min)),
      rough: rough,
    );
  }

  @override
  Widget build(BuildContext context) {
    final closes = _closes ?? const [];
    final drawn = closes.length >= 2;
    // Red when the span closed higher than it began, green when lower;
    // ink while amounts are hidden, for the span may be the holding's own
    // since its first buy.
    final color = markOf(
      widget.hidden || !drawn
          ? AppColors.ink
          : AppColors.ofMarket(closes.last.$2 - closes.first.$2),
    );
    Widget reading(PriceFinger<Entry> read) => HoldingPriceReading(
      closes: closes,
      averages: _averages,
      day: read.day,
      buys: read.buys,
      average: widget.average,
      sinceFirstBuy: _span == _Span.all && _first != null,
      from: _from,
      loading: _loading,
      color: color,
      hidden: widget.hidden,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (drawn)
          ..._line(closes, color, reading)
        else
          SizedBox(
            height: PriceChart.heightOf(context),
            child: Column(
              children: [
                SizedBox(
                  height: PriceChart.headOf(context),
                  child: reading((day: null, buys: null)),
                ),
                Expanded(child: Center(child: _none())),
              ],
            ),
          ),
        const SizedBox(height: Space.s3),
        Segments(
          labels: [for (final span in _Span.values) span.label],
          selected: _span.index,
          onChanged: (i) {
            setState(() => _span = _Span.values[i]);
            _load();
          },
        ),
      ],
    );
  }

  /// [price] as the chart places it: a share price has two decimals at
  /// most; and how one so placed is written.
  static int _hundredths(double price) => roundHalfAwayFromZero(price, 2);
  static String _written(int price, {int? step}) => stockPrice(price / 100);

  /// Why there is no line yet, or none at all.
  Widget _none() => Sentence(
    _loading
        ? ChartWords.reading
        : _failed
        ? ChartWords.unreadable
        : widget.prices != null
        ? ChartWords.noCloses
        : ChartWords.offline,
    style: mutedSmall,
  );

  /// The line over [closes], and under it the key to its rings.
  List<Widget> _line(
    List<(DateTime, double)> closes,
    Color color,
    Widget Function(PriceFinger<Entry> read) reading,
  ) {
    final price = widget.price;
    final typed = price != null && price != closes.last.$2;
    return [
      PriceChart<Entry>(
        points: _points,
        written: _written,
        guide: widget.hidden || widget.average <= 0
            ? null
            : (
                value: _hundredths(widget.average),
                words: ChartWords.averageOf(stockPrice(widget.average)),
              ),
        buys: _circled,
        color: color,
        spoken: _spoken(closes, _range(closes)),
        finger: _finger,
        reading: reading,
      ),
      if (_circled.isNotEmpty || typed) ...[
        const SizedBox(height: Space.s2),
        HoldingPriceLegend(
          buys: _circled.values.fold(0, (sum, on) => sum + on.length),
          last: typed,
        ),
      ],
      ?widget.under?.call(_asClosed, _splits),
    ];
  }
}
