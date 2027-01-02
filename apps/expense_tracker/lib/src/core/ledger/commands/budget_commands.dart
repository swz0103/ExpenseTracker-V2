import 'package:ledger_entries/rules.dart' show budgetIssues;

import '../cache/topic.dart';
import '../models/models.dart';
import '../persistence/write_batch.dart';
import '../repositories/budget_repository.dart';
import '../repositories/category_repository.dart';
import 'command_context.dart';
import 'command_exceptions.dart';
import 'undo.dart';

/// Writes the budgets.
final class BudgetCommands {
  BudgetCommands({
    required this._context,
    required BudgetRepository budgetRepository,
    required this._categories,
  }) : _budgets = budgetRepository;

  final CommandContext _context;
  final BudgetRepository _budgets;
  final CategoryReader _categories;

  /// Sets the budget on [category]; a limit below nothing or a warning
  /// share outside 1% to 100% throws a [RecordRefused].
  /// [investing] is the whole budget's ([Budget.investing]).
  void setBudget(
    String category,
    int limit, {
    int? warning,
    bool? carry,
    bool? investing,
  }) {
    final old = _budgets.forCategory(category);
    final kept = _budgets.all.any((b) => b.category == category);
    // A budget counts spending in the home currency.
    final issues = budgetIssues(
      limit: limit,
      warning: warning ?? old.warning,
      currency: homeCode,
    );
    if (issues.isNotEmpty) throw RecordRefused(issues);
    final month = DateTime.utc(_context.today.year, _context.today.month);
    final budget = Budget(
      category,
      limit,
      warning: warning ?? old.warning,
      carry: carry ?? old.carry,
      carryTurns: kept ? _turns(old, carry ?? old.carry, month) : const [],
      // A budget kept keeps its start, none included (every month, a book
      // kept before starts were); only a new one starts this month.
      since: kept ? old.since : month,
      earlier: kept ? _earlierLimits(old, limit, month) : const [],
      investing: investing ?? old.investing,
    );
    _budgets.put(budget);
    _context.changed(const {Topic.budgets});
    _context.keep(WriteBatch(budgets: [budget]));
  }

  /// [old]'s earlier limits once its limit is [limit] from [month] on:
  /// the months before keep the limit they had, this month and
  /// those after take the new one, a limit of 0 like any other.
  /// A limit set this month, or of a budget that did not count
  /// before it, leaves no step of its own.
  static List<BudgetStep> _earlierLimits(
    Budget old,
    int limit,
    DateTime month,
  ) {
    final kept = [
      for (final step in old.earlier)
        if (!step.until.isAfter(month)) step,
    ];
    if (old.limit == limit) return kept;
    final since = old.since;
    if (since != null && !since.isBefore(month)) return kept;
    final from = kept.isEmpty ? null : kept.last.until;
    if (from != null && !from.isBefore(month)) return kept;
    return [...kept, BudgetStep(month, old.limit)];
  }

  /// The months [old]'s carry was turned on or off, once it is [carry] from
  /// [month] on: the months before keep theirs. Turned back in
  /// the month it was turned, or turned on a budget that did not count
  /// before it, it leaves no turn.
  static List<DateTime> _turns(Budget old, bool carry, DateTime month) {
    if (old.carry == carry) return old.carryTurns;
    if (old.carryTurns.lastOrNull == month) {
      return [...old.carryTurns.take(old.carryTurns.length - 1)];
    }
    final since = old.since;
    if (since != null && !since.isBefore(month)) return old.carryTurns;
    return [...old.carryTurns, month];
  }

  /// Takes away the budget on [category]; the [Undo] puts it back where
  /// it stood, as it was, on the category as it is called then
  /// ([CategoryReader.follow]), unless that has a budget by then.
  /// Null when there is none.
  Undo? removeBudget(String category) {
    final before = _budgets.all;
    if (!before.any((b) => b.category == category)) return null;
    _budgets.remove(category);
    final after = _budgets.all;
    _context.changed(const {Topic.budgets});
    _context.keep(WriteBatch(dropped: [(Collection.budget, category)]));
    final now = _categories.follow(category);
    return () {
      final on = now();
      if (_budgets.all.any((b) => b.category == on)) return;
      final (:put, dropped: _) = _budgets.restore(
        [for (final b in before) b.category == category ? b.renamed(on) : b],
        after,
        {on},
      );
      if (put.isEmpty) return;
      _context.changed(const {Topic.budgets});
      _context.keep(WriteBatch(budgets: put, putBack: true));
    };
  }
}
