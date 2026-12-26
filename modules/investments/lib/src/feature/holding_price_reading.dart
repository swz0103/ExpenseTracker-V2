import 'package:core/percent/percent.dart' show ratioTenths;
import 'package:core/time/utc_days.dart' show dayOf;
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/display/shown.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show Entry;

import '../model/words.dart';

/// What stands over a holding's chart: what the span shown is counted from
/// and how far the price moved over it; or, for the finger, a pill in a
/// wash of the line's colour with the day under it and its close against
/// the average cost, or the buy: when, at what price, how many.
class HoldingPriceReading extends StatelessWidget {
  const HoldingPriceReading({
    super.key,
    required this.closes,
    required this.averages,
    required this.day,
    required this.buys,
    required this.average,
    required this.sinceFirstBuy,
    required this.from,
    required this.loading,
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

  /// What a share cost on average, which a day's close is set against; 0
  /// for none.
  final double average;

  /// Whether the span shown is the holding's own, since its first buy.
  final bool sinceFirstBuy;

  /// The day the span shown begins, and whether its closes are still being
  /// read: the change over it is not told before they all are.
  final DateTime from;
  final bool loading;

  /// The line's colour, which the pill takes.
  final Color color;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    if (buys case final buys? when buys.isNotEmpty) return _bought(buys);
    final close = closes.where((c) => c.$1 == day).firstOrNull;
    return close == null ? _span() : _day(close);
  }

  /// The longest the exchanges stay closed, at the lunar new year: a line
  /// beginning later than that does not begin with its span.
  static const _closedFor = Duration(days: 14);

  /// What the span is counted from, and how far the price moved over it.
  Widget _span() {
    final first = closes.firstOrNull;
    final last = closes.lastOrNull;
    final fromAverage = first != null && averages.contains(first.$1);
    return Row(
      children: [
        Expanded(
          child: KeepFigures(
            child: Text(
              fromAverage
                  ? ChartWords.sinceMonthAverage(formatYM(first.$1))
                  : first != null &&
                        first.$1.difference(dayOf(from)) > _closedFor
                  ? ChartWords.since(formatYMd(first.$1))
                  : sinceFirstBuy
                  ? ChartWords.sinceFirstBuy
                  : ChartWords.thisSpan,
              style: mutedSmall,
            ),
          ),
        ),
        if (loading && first != null) ...[
          const SizedBox(width: Space.s2),
          const Text(ChartWords.stillReading, style: mutedSmall),
        ] else if (first != null && last != null && first.$2 > 0) ...[
          const SizedBox(width: Space.s2),
          _change(
            first.$2,
            last.$2,
            rough: fromAverage || averages.contains(last.$1),
          ),
        ],
      ],
    );
  }

  /// A day's close, or a month's average while its days are not read, set
  /// against the average cost: never while amounts are hidden (review 143
  /// MED-1).
  Widget _day((DateTime, double) close) {
    final (day, price) = close;
    return _pill(
      averages.contains(day)
          ? ChartWords.monthAverage(formatYM(day))
          : formatYMd(day),
      stockPrice(price),
      average > 0 && !hidden
          ? ChartWords.toAverage(ratioPercent((price - average) / average))
          : null,
    );
  }

  /// [picked], the buys on one point: when, at what price, how many.
  Widget _bought(List<Entry> picked) {
    final buy = picked.first;
    final many = picked.length > 1;
    final shares = picked.fold(0, (sum, e) => sum + e.shares);
    final paid = picked.fold(0, (sum, e) => sum + e.amount);
    // Buys on one real day read that day, not only its month (review 77,
    // 4).
    final oneDay = picked.every((e) => dayOf(e.date) == dayOf(buy.date));
    final dots = Shown(hidden);
    return _pill(
      many && !oneDay ? formatYM(buy.date) : formatYMd(buy.date),
      shares == 0 ? null : dots.orDots(stockPrice(paid / shares)),
      many
          ? ChartWords.boughtMany(picked.length, dots.shares(shares))
          : ChartWords.bought(dots.shares(shares)),
      strong: true,
    );
  }

  /// [when], [price] large, and [more] about it, [strong] for a buy.
  Widget _pill(
    String when,
    String? price,
    String? more, {
    bool strong = false,
  }) {
    final ink = deepOf(color);
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: Space.s3),
      decoration: BoxDecoration(
        // The line's own colour washed over the page, not a card on it.
        color: Color.alphaBlend(color.withValues(alpha: 0.14), AppColors.paper),
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(when, style: mutedCaption),
          if (price != null) ...[
            const SizedBox(width: Space.s2),
            Text(
              price,
              style: TextStyle(
                fontSize: TextSize.title,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
          ],
          if (more != null) ...[
            const SizedBox(width: Space.s2),
            Text(
              more,
              style: strong
                  ? TextStyle(
                      fontSize: TextSize.caption,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    )
                  : mutedCaption,
            ),
          ],
        ],
      ),
    );
  }

  /// How far the price moved from [from] to [to], in per cent, red up and
  /// green down; marked rough when [rough]. Its size alone in ink while
  /// amounts are hidden: how a holding moved is the book's own direction
  /// then (review 146 LOW-1).
  Widget _change(double from, double to, {required bool rough}) {
    final ratio = (to - from) / from;
    return Text(
      '${rough ? ChartWords.roughly : ''}'
      '${hidden ? tenthsPercent(ratioTenths(ratio).abs()) : ratioPercent(ratio)}',
      style: TextStyle(
        fontWeight: FontWeight.w800,
        color: hidden ? AppColors.ink : AppColors.ofMarket(ratio),
      ),
    );
  }
}
