import 'dart:collection';

import 'package:core/foundation_values.dart' show BusinessDate, weekdayIndex;

import 'package:ledger_entries/model.dart';

/// What a report sums of a stretch of days, in one pass over its entries
/// (review 45 3): kept a month at a time (`ReportReads.tallyBetween`),
/// so a year is twelve month tallies added up, and a save works out
/// again only the month it touched. Read-only from outside: the app keeps
/// a tally and hands the same one to every report (R107-1), so its sums
/// are getters and its lists and maps views that throw on a change.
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
      t._income += p._income;
      t._expense += p._expense;
      t._dividends += p._dividends;
      t._count += p._count;
      t._days += p._days;
      for (var i = 0; i < 7; i++) {
        t._weekdays[i] += p._weekdays[i];
      }
      final b = p._biggest;
      if (b != null &&
          (t._biggest == null || b.spending > t._biggest!.spending)) {
        t._biggest = b;
      }
      _addAll(t._spending, p._spending);
      _addAll(t._merchantAmounts, p._merchantAmounts);
      _addAll(t._merchantCounts, p._merchantCounts);
      _addAll(t._tags, p._tags);
      t._planned.addAll(p._planned);
    }
    return t;
  }

  int _income = 0;
  int _expense = 0;
  int _dividends = 0;
  int _count = 0;
  int _days = 0;
  Entry? _biggest;
  final _weekdays = List.filled(7, 0);
  final _spending = <String, int>{};
  final _merchantAmounts = <String, int>{};
  final _merchantCounts = <String, int>{};
  final _tags = <String, int>{};
  final _planned = <Entry>[];

  int get income => _income;
  int get expense => _expense;
  int get dividends => _dividends;

  /// How many entries counted.
  int get count => _count;

  /// On how many days.
  int get days => _days;

  /// Spending on each day of the week, Sunday first. Cannot be changed.
  late final List<int> weekdays = UnmodifiableListView(_weekdays);

  /// The largest single spending, the first of two as large.
  Entry? get biggest => _biggest;

  /// Spending by category name, split entries counted in their parts, in
  /// the order the categories were first met. Cannot be changed.
  late final Map<String, int> spending = UnmodifiableMapView(_spending);

  /// The 預定 entries, dated after today: in none of the sums. Cannot be
  /// changed.
  late final List<Entry> planned = UnmodifiableListView(_planned);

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
    _count++;
    _income += e.earning;
    final spent = e.spending;
    _expense += spent;
    _weekdays[weekdayIndex(BusinessDate.of(e.date))] += spent;
    _dividends += e.dividendNet;
    if (e.type == EntryType.expense &&
        (_biggest == null || spent > _biggest!.spending)) {
      _biggest = e;
    }
    for (final (name, value) in e.spendingParts) {
      _spending[name] = (_spending[name] ?? 0) + value;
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
