// Exception to ledger words: 全部支出 is a name the book keeps as data,
// the key of the budget on all spending.

/// What a budget for all spending is kept under, in place of a category.
const allSpending = '全部支出';

final class Budget {
  const Budget(
    this.category,
    this.limit, {
    this.warning = defaultWarning,
    this.carry = false,
    this.since,
    this.earlier = const [],
  });

  /// The share a budget warns at unless it is set otherwise.
  static const defaultWarning = 80;

  /// The shares the budget form offers to warn at; the writing rule
  /// (`budgetIssues`) takes any from 1% to 100%.
  static const warningChoices = [70, 80, 90, 100];

  /// The shares the form shows for a budget that warns at [warning]:
  /// [warningChoices], with [warning] in its place among them when it is
  /// none of them, as a budget restored or imported may be (review 81 #5).
  static List<int> warningChoicesWith(int warning) =>
      warningChoices.contains(warning)
      ? warningChoices
      : ([...warningChoices, warning]..sort());

  /// A category name, [allSpending] for the total, or `#` and a
  /// tag for the spending carrying it, such as `#旅遊`.
  final String category;
  final int limit;

  /// The tag of a tag budget; null for a category or the total.
  String? get tag => category.startsWith('#') ? category.substring(1) : null;

  /// The share used, in percent, at which the budget warns.
  final int warning;

  /// Whether what was left of last month's limit is added to this month's:
  /// at most the whole limit, whatever last month's refunds came to.
  final bool carry;

  /// The first day of the first month the budget counts; null when not
  /// known.
  final DateTime? since;

  /// The limits it had before [limit] (D128), the oldest first: each
  /// counts for the months before its [BudgetStep.until], from the end of
  /// the one before it; [limit] counts from the last one's on. None for a
  /// budget whose limit never changed, or a book kept before the history
  /// was: [limit] then counts for every month.
  final List<BudgetStep> earlier;

  /// Whether the budget counts in [year]/[month]: from the month of
  /// [since] on, and every month when that is not known. Before it the
  /// budget did not exist: it allows nothing and is not shown (review 81
  /// #2). The one place that reads [since].
  bool countsIn(int year, int month) {
    final first = since;
    return first == null ||
        !DateTime.utc(
          year,
          month,
        ).isBefore(DateTime.utc(first.year, first.month));
  }

  /// The limit of [year]/[month]: the one it had then (D128).
  int limitIn(int year, int month) {
    final at = DateTime.utc(year, month);
    for (final step in earlier) {
      if (at.isBefore(step.until)) return step.limit;
    }
    return limit;
  }

  /// This budget under the name [category], as when it is renamed.
  Budget renamed(String category) => Budget(
    category,
    limit,
    warning: warning,
    carry: carry,
    since: since,
    earlier: earlier,
  );
}

/// A limit a budget had before it was changed: [limit] for the months
/// before [until], the first day of the month the change counted from.
final class BudgetStep {
  const BudgetStep(this.until, this.limit);

  final DateTime until;
  final int limit;

  @override
  bool operator ==(Object other) =>
      other is BudgetStep && other.until == until && other.limit == limit;

  @override
  int get hashCode => Object.hash(until, limit);
}
