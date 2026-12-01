import 'package:core/foundation_values.dart' show BusinessDate, weekdayIndex;

import 'package:ledger_entries/model.dart';

/// What a report sums of a stretch of days, in one pass over its entries
/// (review 45 3): kept a month at a time (`ReportService.tallyBetween`),
/// so a year is twelve month tallies added up, and a save works out
/// again only the month it touched.
final class PeriodTally {
  PeriodTally._();

  /// The tally of [entries], those that count [today] summed, the rest
  /// (預定, D25) listed in [planned].
  factory PeriodTally.of(Iterable<Entry> entries, DateTime today) {
    final t = PeriodTally._();
    final days = <DateTime>{};
    for (final e in entries) {
      if (isPlanned(e, today)) {
        t._planned.add(e);
        continue;
      }
      t._add(e);
      days.add(e.date);
    }
    t._days = days.length;
    return t;
  }

  /// [parts] added up, in order: stretches of days that do not overlap.
  factory PeriodTally.sum(Iterable<PeriodTally> parts) {
    final t = PeriodTally._();
    for (final p in parts) {
      t.income += p.income;
      t.expense += p.expense;
      t.dividends += p.dividends;
      t.count += p.count;
      t._days += p._days;
      for (var i = 0; i < 7; i++) {
        t.weekdays[i] += p.weekdays[i];
      }
      final b = p.biggest;
      if (b != null &&
          (t.biggest == null || b.spending > t.biggest!.spending)) {
        t.biggest = b;
      }
      _addAll(t.spending, p.spending);
      _addAll(t._merchantAmounts, p._merchantAmounts);
      _addAll(t._merchantCounts, p._merchantCounts);
      _addAll(t._tags, p._tags);
      t._planned.addAll(p._planned);
    }
    return t;
  }

  int income = 0;
  int expense = 0;
  int dividends = 0;

  /// How many entries counted.
  int count = 0;
  int _days = 0;

  /// On how many days.
  int get days => _days;

  /// Spending on each day of the week, Sunday first.
  final weekdays = List.filled(7, 0);

  /// The largest single spending, the first of two as large.
  Entry? biggest;

  /// Spending by category name, split entries counted in their parts, in
  /// the order the categories were first met.
  final spending = <String, int>{};
  final _merchantAmounts = <String, int>{};
  final _merchantCounts = <String, int>{};
  final _tags = <String, int>{};
  final _planned = <Entry>[];

  /// The 預定 entries, dated after today: in none of the sums.
  List<Entry> get planned => _planned;

  /// Spending by merchant, largest first, with how many times each was
  /// paid.
  List<(String, int, int)> get merchants => [
    for (final MapEntry(:key, :value) in _merchantAmounts.entries)
      (key, _merchantCounts[key] ?? 0, value),
  ]..sort((a, b) => b.$3.compareTo(a.$3));

  /// Spending by tag, largest first.
  List<(String, int)> get tags =>
      [for (final MapEntry(:key, :value) in _tags.entries) (key, value)]
        ..sort((a, b) => b.$2.compareTo(a.$2));

  void _add(Entry e) {
    count++;
    income += e.earning;
    final spent = e.spending;
    expense += spent;
    weekdays[weekdayIndex(BusinessDate.of(e.date))] += spent;
    dividends += e.dividendNet;
    if (e.type == EntryType.expense &&
        (biggest == null || spent > biggest!.spending)) {
      biggest = e;
    }
    for (final (name, value) in e.spendingParts) {
      spending[name] = (spending[name] ?? 0) + value;
    }
    if (e.type == EntryType.expense && e.merchant.isNotEmpty) {
      _merchantAmounts[e.merchant] =
          (_merchantAmounts[e.merchant] ?? 0) + spent;
      _merchantCounts[e.merchant] = (_merchantCounts[e.merchant] ?? 0) + 1;
    }
    if (spent != 0) {
      for (final tag in e.tags) {
        _tags[tag] = (_tags[tag] ?? 0) + spent;
      }
    }
  }

  static void _addAll(Map<String, int> into, Map<String, int> from) {
    for (final MapEntry(:key, :value) in from.entries) {
      into[key] = (into[key] ?? 0) + value;
    }
  }
}
