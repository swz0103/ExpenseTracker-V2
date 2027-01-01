import 'package:core/time/utc_days.dart';

/// What one unit of each currency was worth in NT$ on [day], by its code.
/// To be looked at, so plain numbers: an amount of the book is worked out
/// at the ledger's own rates, never at these.
final class RatesOn {
  const RatesOn(this.day, this.worth, {this.at = const {}});

  final DateTime day;
  final Map<String, double> worth;

  /// When each rate was traded at, for the rates of the moment; none for
  /// a day's.
  final Map<String, DateTime> at;
}

/// The latest days there are rates of, oldest first, the last with the
/// rates of the moment where there are any: today's worth of a currency,
/// and how far it moved over a week.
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

  /// The day [worthOf] is of, and when on it for a rate of the moment.
  ({DateTime day, DateTime? at})? whenOf(String code) =>
      switch (_latest(code)) {
        final on? => (day: on.day, at: on.at[code]),
        null => null,
      };

  /// How far a rate of the moment may be from the day's before it is taken
  /// for a slip of its source: no currency moves so far in a day or two.
  static const _slip = 0.1;

  /// Whether [worth] of [code] on [day] is that far from what the days
  /// last said, if they said it of late.
  bool _slipped(String code, double worth, DateTime day) {
    final last = _latest(code);
    return last != null &&
        day.difference(last.day).inDays <= span &&
        (worth / last.worth[code]! - 1).abs() > _slip;
  }

  /// These days with [now], the rates of the moment, on its day, in place
  /// of those the day has: what both 匯率 and 走勢 then show. One far from
  /// what the days say is left out.
  RateDays withNow(RatesOn now) {
    final worth = {
      for (final MapEntry(key: code, value: rate) in now.worth.entries)
        if (!_slipped(code, rate, now.day)) code: rate,
    };
    if (worth.isEmpty) return this;
    final same = days.where((on) => on.day == now.day).firstOrNull;
    return RateDays([
      for (final on in days)
        if (on != same) on,
      RatesOn(
        now.day,
        {...?same?.worth, ...worth},
        at: {for (final code in worth.keys) code: ?now.at[code]},
      ),
    ]);
  }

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
