import 'package:core/time/utc_days.dart';

/// What one unit of each currency was worth in NT$ on [day], by its code.
/// To be looked at, so plain numbers: an amount of the book is worked out
/// at the ledger's own rates, never at these.
final class RatesOn {
  const RatesOn(this.day, this.worth);

  final DateTime day;
  final Map<String, double> worth;
}

/// The latest days there are rates of, oldest first: today's worth of a
/// currency, and how far it moved over a week.
final class RateDays {
  RateDays(Iterable<RatesOn> days)
    : days = List.unmodifiable(
        days.toList()..sort((a, b) => a.day.compareTo(b.day)),
      );

  final List<RatesOn> days;

  /// How many days back are asked for, to have one a week before the
  /// latest whatever the weekend: a source writes the day after.
  static const span = 10;

  bool get isEmpty => days.isEmpty;

  /// The latest day there are rates of; null with none.
  DateTime? get asOf => days.lastOrNull?.day;

  /// What one unit of [code] is worth, on the latest day that says; null
  /// with none. NT$ itself is always 1.
  double? worthOf(String code) => _latest(code)?.worth[code];

  RatesOn? _latest(String code, {DateTime? by}) {
    for (final on in days.reversed) {
      if (by != null && on.day.isAfter(by)) continue;
      if (on.worth.containsKey(code)) return on;
    }
    return null;
  }

  /// How far [code] moved over the week to its latest day, 0.01 for up a
  /// hundredth; null when there is no day so far back.
  double? moveOf(String code) {
    final now = _latest(code);
    if (now == null) return null;
    final week = now.day.subtract(const Duration(days: DateTime.daysPerWeek));
    final before = _latest(code, by: dayOf(week));
    return before == null ? null : now.worth[code]! / before.worth[code]! - 1;
  }
}
