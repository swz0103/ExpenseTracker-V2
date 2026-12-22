import 'returns.dart';

import 'package:core/percent/percent.dart' show divideRounded;
import 'package:core/time/utc_days.dart';

/// The dividends expected within a year from today, as 股息 shows them:
/// this month and the twelve after it ([monthsShown], D156; this month's
/// guesses are those not yet paid), each month's sum by holding, the
/// holdings by how much they pay in all, and each month's total.
final class DividendOutlook {
  DividendOutlook._(this.months, this.byMonth, this.yearOf, this.order);

  factory DividendOutlook.of(List<DividendGuess> guesses, DateTime today) {
    final months = [for (var k = 0; k < monthsShown; k++) monthStart(today, k)];
    // By month, then by holding; several from one holding in a month add
    // up.
    final byMonth = [for (final _ in months) <String, int>{}];
    for (final g in guesses) {
      final k = months.indexWhere(
        (m) => m.year == g.month.year && m.month == g.month.month,
      );
      if (k < 0) continue;
      byMonth[k][g.code] = (byMonth[k][g.code] ?? 0) + g.amount;
    }
    final totals = <String, int>{};
    for (final month in byMonth) {
      for (final MapEntry(:key, :value) in month.entries) {
        totals[key] = (totals[key] ?? 0) + value;
      }
    }
    return DividendOutlook._(
      months,
      byMonth,
      totals,
      totals.keys.toList()..sort((a, b) => totals[b]!.compareTo(totals[a]!)),
    );
  }

  /// How many months it shows: this one and the twelve after it (D156,
  /// known defect INV-02: a guess due later this month was in no bar).
  static const monthsShown = 13;

  /// The months shown, each as its first day.
  final List<DateTime> months;

  /// Each month's dividends, by holding code.
  final List<Map<String, int>> byMonth;

  /// What each holding pays in all, by its code.
  final Map<String, int> yearOf;

  /// The holdings, the one paying most in all first.
  final List<String> order;

  /// Each month's total.
  late final List<int> sums = [
    for (final m in byMonth) m.values.fold(0, (a, b) => a + b),
  ];

  /// The year's total.
  late final int total = sums.fold(0, (a, b) => a + b);

  /// The [total] by month: a year's dividends, for each guess is a year on
  /// from when it was paid (D156), though thirteen months are shown.
  late final int monthly = divideRounded(total, DateTime.monthsPerYear);

  /// The places in [months] of those with any, the soonest first.
  late final List<int> paying = [
    for (final (i, sum) in sums.indexed)
      if (sum > 0) i,
  ];
}
