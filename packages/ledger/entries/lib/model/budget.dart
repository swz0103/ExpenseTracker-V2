/// A budget as the book keeps it: shared by the
/// app's ledger, which keeps and writes it, and the budgets module, which
/// works out its figures. Whether one may be kept is `budgetIssues`.
library;

import 'package:core/time/utc_days.dart' show monthStart;

import 'entry.dart' show Entry;

/// What a budget for all spending is kept under, in place of a category.
// Exception to ledger words: a name the book keeps as data, which cannot
// follow what the screens say.
const allSpending = '全部支出';

/// What the budget for buying shares ([Entry.invested]) is kept under, in
/// place of a category. Buying is no spending: [allSpending] counts it
/// only when asked to ([Budget.investing]).
// Exception to ledger words: a name the book keeps as data, as above.
const allInvesting = '全部投資';

final class Budget {
  const Budget(
    this.category,
    this.limit, {
    this.warning = defaultWarning,
    this.carry = false,
    this.carryTurns = const [],
    this.since,
    this.earlier = const [],
    this.investing = false,
  });

  /// The share a budget warns at unless it is set otherwise.
  static const defaultWarning = 80;

  /// The shares the budget form offers to warn at; the writing rule
  /// (`budgetIssues`) takes any from 1% to 100%.
  static const warningChoices = [70, 80, 90, 100];

  /// The shares the form shows for a budget that warns at [warning]:
  /// [warningChoices], with [warning] in its place among them when it is
  /// none of them, as a budget restored or imported may be.
  static List<int> warningChoicesWith(int warning) =>
      warningChoices.contains(warning)
      ? warningChoices
      : ([...warningChoices, warning]..sort());

  /// A category name, [allSpending] for the total, [allInvesting] for
  /// buying shares, or `#` and a tag for the spending carrying it, such as
  /// `#旅遊`.
  final String category;
  final int limit;

  /// The tag of a tag budget; null for any other.
  String? get tag => category.startsWith('#') ? category.substring(1) : null;

  /// The share used, in percent, at which the budget warns.
  final int warning;

  /// Whether what was left of last month's limit is added to this month's:
  /// at most the whole limit, whatever last month's refunds came to.
  /// As it stands now; what it was in a month, [carriesIn].
  final bool carry;

  /// The first days of the months from which [carry] was turned on or off,
  /// the oldest first, so the months before keep what they allowed.
  /// None for one never turned, or kept before this was: [carry]
  /// then holds for every month.
  final List<DateTime> carryTurns;

  /// The first day of the first month the budget counts; null when not
  /// known.
  final DateTime? since;

  /// The limits it had before [limit], the oldest first: each
  /// counts for the months before its [BudgetStep.until], from the end of
  /// the one before it; [limit] counts from the last one's on. None for a
  /// budget whose limit never changed, or a book kept before the history
  /// was: [limit] then counts for every month.
  final List<BudgetStep> earlier;

  /// Whether the whole budget ([allSpending]) counts what buying shares
  /// took beside the spending; for every month, as what it leaves out is.
  /// Nothing on any other budget.
  final bool investing;

  /// Whether the budget counts in [year]/[month]: from the month of
  /// [since] on, and every month when that is not known. Before it the
  /// budget did not exist: it allows nothing and is not shown.
  /// The one place that reads [since].
  bool countsIn(int year, int month) {
    final first = since;
    return first == null ||
        !DateTime.utc(
          year,
          month,
        ).isBefore(DateTime.utc(first.year, first.month));
  }

  /// The limit of [year]/[month]: the one it had then.
  int limitIn(int year, int month) {
    final at = DateTime.utc(year, month);
    for (final step in earlier) {
      if (at.isBefore(step.until)) return step.limit;
    }
    return limit;
  }

  /// Whether what the month before left was added to [year]/[month]'s.
  bool carriesIn(int year, int month) {
    final at = DateTime.utc(year, month);
    final since = carryTurns.where((turn) => turn.isAfter(at)).length;
    return since.isEven ? carry : !carry;
  }

  /// This budget and [other] as one, kept under this one's name, its
  /// warning share and carry, as when [other]'s category is merged into
  /// this one's. [within] (the merged category was under this one,
  /// whose spending it already counted) keeps this one as it was, its
  /// start and its limits; else it counts from the earlier
  /// start, each month's limit the two limits of then ([_summedSteps]).
  Budget mergedWith(Budget other, {required bool within}) => Budget(
    category,
    within ? limit : limit + other.limit,
    warning: warning,
    carry: carry,
    carryTurns: carryTurns,
    since: within ? since : _earlier(since, other.since),
    earlier: within ? earlier : _summedSteps(this, other),
    investing: investing,
  );

  /// This budget under the name [category], as when it is renamed.
  Budget renamed(String category) => Budget(
    category,
    limit,
    warning: warning,
    carry: carry,
    carryTurns: carryTurns,
    since: since,
    earlier: earlier,
    investing: investing,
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

/// The earlier limits of [a] and [b] merged into one budget:
/// at each month either changed or began counting, the sum of the two
/// limits in force the month before it, a budget not yet counting then
/// ([Budget.countsIn]) adding nothing, as `BudgetService.allowance` reads
/// it. Steps no different from the next are left out.
List<BudgetStep> _summedSteps(Budget a, Budget b) {
  int of(Budget x, DateTime m) =>
      x.countsIn(m.year, m.month) ? x.limitIn(m.year, m.month) : 0;

  final first = _earlier(a.since, b.since);
  final bounds = {
    for (final x in [a, b]) ...[
      for (final step in x.earlier) step.until,
      ?x.since,
    ],
  }.where((d) => first == null || d.isAfter(first)).toList()..sort();
  final steps = <BudgetStep>[];
  for (final until in bounds) {
    final m = monthStart(until, -1);
    steps.add(BudgetStep(until, of(a, m) + of(b, m)));
  }
  final last = a.limit + b.limit;
  return [
    for (final (i, step) in steps.indexed)
      if (step.limit != (i + 1 < steps.length ? steps[i + 1].limit : last))
        step,
  ];
}

/// The earlier of two budgets' starts; none (counted from the first
/// month) when either has none.
DateTime? _earlier(DateTime? a, DateTime? b) =>
    a == null || b == null ? null : (a.isBefore(b) ? a : b);
