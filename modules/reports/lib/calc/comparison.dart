import 'package:ledger_entries/rules.dart' show byTopCategory;

import 'package:design/words/words.dart';

import '../model/words.dart';
import 'report.dart' show ReportSource;

/// What a stretch of days came to: income, spending, and spending by
/// category.
final class PeriodSums {
  const PeriodSums(this.income, this.expense, this.byCategory);

  final int income;
  final int expense;
  final Map<String, int> byCategory;

  int get left => income - expense;
}

/// The sums of the days from [from] to [to], both counted; spending by
/// top category, its subcategories included (D54), as the report's
/// blocks count it (review 48 #4).
PeriodSums sumsBetween(ReportSource source, DateTime from, DateTime to) {
  final (income, expense) = source.totalsBetween(from, to);
  return PeriodSums(
    income,
    expense,
    byTopCategory(source.spendingBetween(from, to), source.parentOf),
  );
}

/// One line of a comparison: what it is, and its amount in each period.
typedef CompareRow = (String, int, int);

/// Two periods side by side: income, spending and what was left, then
/// each category spent on in either, the largest difference first.
List<CompareRow> compare(PeriodSums a, PeriodSums b) {
  int gap(String n) => ((a.byCategory[n] ?? 0) - (b.byCategory[n] ?? 0)).abs();
  final names = {...a.byCategory.keys, ...b.byCategory.keys}.toList()
    ..sort((x, y) => gap(y).compareTo(gap(x)));
  return [
    (Words.income, a.income, b.income),
    (Words.expense, a.expense, b.expense),
    (ReportWords.left, a.left, b.left),
    for (final n in names) (n, a.byCategory[n] ?? 0, b.byCategory[n] ?? 0),
  ];
}
