import 'package:ledger_entries/model.dart';
import 'package:ledger_reports/calc/period_tally.dart';
import 'package:ledger_reports/calc/report.dart';

/// A book as a report reads it, from a list of [entries]: each sum is
/// [PeriodTally]'s over the days asked, net worth what came in less what
/// went out up to a day, and [parents] the categories' parents.
class FakeSource implements ReportSource {
  FakeSource(this.entries, {required this.today, this.parents = const {}});

  final List<Entry> entries;
  final DateTime today;
  final Map<String, String> parents;

  @override
  PeriodTally tallyBetween(DateTime from, DateTime to) => PeriodTally.of([
    for (final e in entries)
      if (!e.date.isBefore(from) && !e.date.isAfter(to)) e,
  ], today);

  @override
  (int, int) totalsBetween(DateTime from, DateTime to) {
    final t = tallyBetween(from, to);
    return (t.income, t.expense);
  }

  @override
  Map<String, int> spendingBetween(DateTime from, DateTime to) =>
      tallyBetween(from, to).spending;

  @override
  int netWorthAt(DateTime day) => [
    for (final e in countedOn(entries, today))
      if (!e.date.isAfter(day)) e.earning - e.spending,
  ].fold(0, (sum, x) => sum + x);

  @override
  List<Entry> inMonth(int year, int month) => [
    for (final e in entries)
      if (e.date.year == year && e.date.month == month) e,
  ];

  @override
  String? parentOf(String name) => parents[name];
}

var _n = 0;

/// A spending of [amount] on [day] under [category].
Entry spend(
  DateTime day,
  int amount,
  String category, {
  String merchant = '',
  List<String> tags = const [],
}) => Entry(
  id: 'e${_n++}',
  date: day,
  type: EntryType.expense,
  amount: amount,
  account: 'bank',
  category: category,
  merchant: merchant,
  tags: tags,
);

/// An income of [amount] on [day].
Entry earn(DateTime day, int amount) => Entry(
  id: 'e${_n++}',
  date: day,
  type: EntryType.income,
  amount: amount,
  account: 'bank',
  category: '薪資',
);

/// A refund of [amount] on [day] under [category].
Entry refund(DateTime day, int amount, String category) => Entry(
  id: 'e${_n++}',
  date: day,
  type: EntryType.income,
  amount: amount,
  account: 'bank',
  category: category,
  refundOf: 'gone',
);
