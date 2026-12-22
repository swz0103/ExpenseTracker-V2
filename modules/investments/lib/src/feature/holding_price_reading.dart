import 'package:core/percent/percent.dart' show ratioTenths;
import 'package:core/time/utc_days.dart' show dayOf;
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/display/shown.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show Entry;

import '../model/words.dart';

/// The line over a holding's chart: the buy under the finger, the day's
/// close under it, or what the span shown is counted from; then, at the
/// end, how far the price moved over it, or since that buy.
class HoldingPriceReading extends StatelessWidget {
  const HoldingPriceReading({
    super.key,
    required this.closes,
    required this.averages,
    required this.day,
    required this.buys,
    required this.price,
    required this.sinceFirstBuy,
    required this.color,
    required this.hidden,
  });

  /// The closes shown, oldest first, and the days among them that are a
  /// month's average.
  final List<(DateTime, double)> closes;
  final Set<DateTime> averages;

  /// The day under the finger, or the [buys] picked on one point.
  final DateTime? day;
  final List<Entry>? buys;

  /// The holding's price, which [buys] are set against.
  final double price;

  /// Whether the span shown is the holding's own, since its first buy.
  final bool sinceFirstBuy;

  /// The line's colour, for the dot beside a buy.
  final Color color;
  final bool hidden;

  @override
  Widget build(BuildContext context) => switch (buys) {
    final buys? when buys.isNotEmpty => _bought(buys),
    _ => _span(),
  };

  /// The day under the finger, or the span; how far it moved.
  Widget _span() {
    final first = closes.firstOrNull;
    final last = closes.lastOrNull;
    final shown = closes.where((c) => c.$1 == day).firstOrNull;
    final fromAverage = first != null && averages.contains(first.$1);
    return _row(
      KeepFigures(
        child: Text(
          shown == null
              ? (fromAverage
                    ? ChartWords.sinceMonthAverage(formatYM(first.$1))
                    : sinceFirstBuy
                    ? ChartWords.sinceFirstBuy
                    : ChartWords.thisSpan)
              : averages.contains(shown.$1)
              ? ChartWords.monthAverage(
                  formatYM(shown.$1),
                  stockPrice(shown.$2),
                )
              : '${formatYMd(shown.$1)} ${ChartWords.close(stockPrice(shown.$2))}',
          style: mutedSmall,
        ),
      ),
      first != null && last != null && first.$2 > 0
          ? _change(
              first.$2,
              last.$2,
              rough: fromAverage || averages.contains(last.$1),
            )
          : null,
    );
  }

  /// [picked], the buys on one point: when, how many at what price, and
  /// how they stand now.
  Widget _bought(List<Entry> picked) {
    final buy = picked.first;
    final many = picked.length > 1;
    final shares = picked.fold(0, (sum, e) => sum + e.shares);
    final paid = picked.fold(0, (sum, e) => sum + e.amount);
    final at = shares == 0 ? 0.0 : paid / shares;
    // Buys on one real day read that day, not only its month (review 77,
    // 4).
    final oneDay = picked.every((e) => dayOf(e.date) == dayOf(buy.date));
    final dots = Shown(hidden);
    final when = many && !oneDay ? formatYM(buy.date) : formatYMd(buy.date);
    final what = many
        ? ChartWords.boughtMany(picked.length, dots.shares(shares))
        : ChartWords.bought(dots.shares(shares));
    return _row(
      KeepFigures(
        child: Text.rich(
          TextSpan(
            text: '$when $what',
            style: const TextStyle(fontWeight: FontWeight.w800),
            children: [
              if (at > 0)
                TextSpan(
                  text: '  @ ${dots.orDots(stockPrice(at))}',
                  style: mutedSmall,
                ),
            ],
          ),
        ),
      ),
      // The book's own, so neither its sign nor its colour while amounts
      // are hidden.
      at > 0
          ? _change(
              at,
              price,
              prefix: many ? ChartWords.theseLots : ChartWords.thisLot,
            )
          : null,
      mark: true,
    );
  }

  Widget _row(Widget words, Widget? change, {bool mark = false}) => Row(
    children: [
      if (mark) ...[
        SizedBox.square(
          dimension: 10,
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: Space.s2),
      ],
      Expanded(child: words),
      if (change != null) ...[const SizedBox(width: Space.s2), change],
    ],
  );

  /// How far the price moved from [from] to [to], in per cent, red up and
  /// green down, after [prefix]; marked rough when [rough]. Its size
  /// alone in ink while amounts are hidden: how a holding moved is the
  /// book's own direction then (review 146 LOW-1).
  Widget _change(
    double from,
    double to, {
    String prefix = '',
    bool rough = false,
  }) {
    final ratio = (to - from) / from;
    return Text(
      '$prefix${rough ? ChartWords.roughly : ''}'
      '${hidden ? tenthsPercent(ratioTenths(ratio).abs()) : ratioPercent(ratio)}',
      style: TextStyle(
        fontWeight: FontWeight.w800,
        color: hidden ? AppColors.ink : AppColors.ofMarket(ratio),
      ),
    );
  }
}
