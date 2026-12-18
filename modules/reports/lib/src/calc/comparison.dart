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

/// The sums of the days from [from] to [to], both counted, those exact
/// days (R107-6: a report rounds its 自訂 span to whole months, 比較
/// keeps the days picked); spending by top category, its subcategories
/// included (D54), as the report's blocks count it (review 48 #4). From
/// the month tallies the app keeps ([ReportSource.tallyBetween]): each
/// whole month's kept, the months cut by [from] or [to] for those days
/// alone, so a build after a save works out only the month it touched
/// rather than every entry of both periods (review 93, R93-3).
PeriodSums sumsBetween(ReportSource source, DateTime from, DateTime to) {
  final tally = source.tallyBetween(from, to);
  return PeriodSums(
    tally.income,
    tally.expense,
    byTopCategory(tally.spending, source.parentOf),
  );
}

/// One line of a comparison: what it is, and its amount in each period.
typedef CompareRow = (String, int, int);

/// Two periods side by side: income, spending and what was left, then
/// each category spent on in either, the largest difference first, a tie
/// by name: the rows don't hang on the order the sums met the
/// categories in, which the month tallies don't keep (R93-3).
List<CompareRow> compare(PeriodSums a, PeriodSums b) {
  int gap(String n) => ((a.byCategory[n] ?? 0) - (b.byCategory[n] ?? 0)).abs();
  final names = {...a.byCategory.keys, ...b.byCategory.keys}.toList()
    ..sort((x, y) {
      final by = gap(y).compareTo(gap(x));
      return by != 0 ? by : x.compareTo(y);
    });
  return [
    (Words.income, a.income, b.income),
    (Words.expense, a.expense, b.expense),
    (ReportWords.left, a.left, b.left),
    for (final n in names) (n, a.byCategory[n] ?? 0, b.byCategory[n] ?? 0),
  ];
}
