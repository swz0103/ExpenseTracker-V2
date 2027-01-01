/// The port the budgets module's figures read the book through, beside
/// the [Budget] it reads: shared, so the app's ledger answers it without
/// knowing the module.
library;

import '../model.dart';
import 'budget.dart';

/// What the budgets' figures read of the book: the budgets, a month's
/// spending and its entries, and which category is under which. The app
/// answers each from the one place it decides it (its report service's
/// month totals, its entries by month), so a budget and a report never
/// disagree; the budgets module keeps one `BudgetService` for each.
abstract interface class BudgetSpending {
  /// The book's day today: a 預定 entry counts from its day on.
  DateTime get today;

  /// The day of the book's first entry: where the months begin.
  DateTime get firstDay;

  /// A number that changes whenever the book does: a figure kept for one
  /// is read again after it moves.
  int get revision;

  /// Every budget, in the order set.
  List<Budget> get budgets;

  /// The budget on [category]: a category's name, a `#` and a tag,
  /// [allSpending] or [allInvesting]; a budget of nothing when none is set.
  Budget budgetFor(String category);

  /// The categories whose spending, with that of the categories under
  /// them, the whole budget leaves out.
  Set<String> get outside;

  /// All spending of [year]/[month], as the reports count it.
  int expense(int year, int month);

  /// The entries of [year]/[month], 預定 ones too: each figure takes
  /// them through `countedOn`.
  List<Entry> inMonth(int year, int month);

  /// The entry [id]; null when the book no longer has it.
  Entry? byId(String id);

  /// The category [name] is under; null for a top one.
  String? parentOf(String name);
}
