import 'package:core/money/amount_format.dart' show roundHalfAwayFromZero;
import 'package:core/time/utc_days.dart';

import 'rate_days.dart';

/// How far back a line goes: [months] before its last day.
enum RateSpan {
  month(1),
  quarter(3),
  halfYear(6),
  year(12);

  const RateSpan(this.months);

  final int months;
}

/// What one unit of a currency was worth in NT$ day by day, oldest first.
final class RateLine {
  RateLine(Iterable<(DateTime, double)> days, {this.old = false})
    : days = List.unmodifiable(days);

  final List<(DateTime, double)> days;

  /// Whether it is the one of an earlier time, as there was none to be had
  /// now.
  final bool old;

  /// The part of it over [span], the day it begins on with it.
  RateLine over(RateSpan span) {
    final last = days.lastOrNull;
    if (last == null) return this;
    final from = monthsAfter(last.$1, -span.months);
    return RateLine(days.where((d) => !d.$1.isBefore(from)));
  }

  /// This line of [code], ending as [latest] says: its days where it has
  /// them, and none after its last. The two are downloaded apart, and a
  /// day's rate is still filled in while it lasts: without this the line
  /// ended on another rate than the page before it shows.
  RateLine endingAs(RateDays latest, String code) {
    final shown = [
      for (final on in latest.days)
        if (on.worth[code] case final worth?) (on.day, worth),
    ];
    if (shown.isEmpty) return this;
    final from = shown.first.$1;
    return RateLine([
      ...days.where((d) => d.$1.isBefore(from)),
      ...shown,
    ], old: old);
  }

  double get last => days.last.$2;

  /// How far it moved from its first day to its last: 0.014 for up 1.4%.
  double get move => last / days.first.$2 - 1;

  /// What it was worth on [day]; null when there is none.
  double? on(DateTime? day) => days.where((d) => d.$1 == day).firstOrNull?.$2;
}

/// How a rate is written: how many [units] of the currency it is of, and
/// to how many [decimals], so a small currency keeps its figures: 1 日圓
/// = 0.2042, 1 韓圓 = 0.02496, 1,000 越南盾 = 1.270.
final class RateScale {
  const RateScale._(this.units, this.decimals);

  /// How [worth], what one unit is worth in NT$, is best written.
  factory RateScale.of(double worth) {
    final units = worth < 0.01 ? 1000 : 1;
    final shown = worth * units;
    return RateScale._(
      units,
      shown >= 10
          ? 2
          : shown >= 1
          ? 3
          : shown >= 0.1
          ? 4
          : 5,
    );
  }

  final int units;
  final int decimals;

  /// Two more digits than are written: a line that moves by less than the
  /// last one written still moves.
  int get _places => decimals + 2;

  /// [worth] of one unit as a chart places it, in whole steps, and back as
  /// the rate written.
  int placed(double worth) => roundHalfAwayFromZero(worth * units, _places);
  double written(int placed) => placed / _tens(_places);

  /// The decimals the rates [step] apart need: 3 for 0.195, 0.200, 0.205.
  int decimalsOf(int step) {
    var decimals = _places;
    for (var rest = step; decimals > 0 && rest % 10 == 0; rest ~/= 10) {
      decimals--;
    }
    return decimals;
  }

  static int _tens(int places) => places == 0 ? 1 : 10 * _tens(places - 1);
}
