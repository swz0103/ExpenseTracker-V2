import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart' show ParentOf, byTopCategory;

/// What a month came to, summed as a report sums it (`PeriodTally`): what
/// came in, what was spent, and spending by category, subcategories
/// counted with the one at their top (D54). Entries dated after `today`
/// count in none of it (D25).
final class MonthFlow {
  factory MonthFlow.of(
    Iterable<Entry> entries,
    DateTime today, {
    required ParentOf parentOf,
  }) {
    final counted = List<Entry>.unmodifiable(countedOn(entries, today));
    var income = 0;
    var expense = 0;
    final byName = <String, int>{};
    for (final e in counted) {
      income += e.earning;
      expense += e.spending;
      for (final (name, value) in e.spendingParts) {
        byName[name] = (byName[name] ?? 0) + value;
      }
    }
    return MonthFlow._(
      counted,
      income,
      expense,
      Map.unmodifiable(byTopCategory(byName, parentOf)),
      parentOf,
    );
  }

  MonthFlow._(
    this.entries,
    this.income,
    this.expense,
    this.byCategory,
    this.parentOf,
  );

  /// The month's entries that count.
  final List<Entry> entries;
  final int income;
  final int expense;

  /// Spending by top category; below nothing where more was given back
  /// than spent.
  final Map<String, int> byCategory;
  final ParentOf parentOf;

  /// What was left of the income; below nothing when more was spent.
  int get left => income - expense;

  /// How much of the income was left, 0 to 1; null with no income, which
  /// has no share (UX-04).
  double? get kept => income > 0 ? (left / income).clamp(0.0, 1.0) : null;

  /// The days of the month with an entry.
  late final Set<int> days = {for (final e in entries) e.date.day};

  /// The categories money was spent on, the most first, a tie by name.
  late final List<(String, int)> largest =
      [
        for (final MapEntry(:key, :value) in byCategory.entries)
          if (value > 0) (key, value),
      ]..sort((a, b) {
        final byAmount = b.$2.compareTo(a.$2);
        return byAmount != 0 ? byAmount : a.$1.compareTo(b.$1);
      });
}
