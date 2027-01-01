import 'package:ledger_accounts/model.dart' show Category;

import '../calc/budget_service.dart';

import 'package:ledger_entries/model/budget.dart' show Budget;
import 'package:ledger_entries/model/budget_reads.dart';

/// What 預算管理 reads of the book and changes in it, past what the
/// figures read ([BudgetSpending]): the app's own [service] (kept by the
/// book, so a figure is read once), the spending categories and tags a
/// budget can be set on, and setting or taking one away. The app answers
/// it from its ledger (`app/ledger_budgets.dart`).
abstract interface class BudgetBook implements BudgetSpending {
  /// The budgets' figures over this book.
  BudgetService get service;

  /// The categories of spending, as the pickers list them.
  List<Category> get spendingCategories;

  /// The category [name]: its icon and colour.
  Category category(String name);

  /// The tags the book uses, the most used first.
  List<String> get tags;

  /// Sets the budget on [category] to [limit] from this month on, with
  /// [warning], [carry] and, on the whole budget, [investing]
  /// ([Budget.investing]) when given, else as they were.
  void setBudget(
    String category,
    int limit, {
    int? warning,
    bool? carry,
    bool? investing,
  });

  /// Leaves the spending under [categories], and no others, out of the
  /// whole budget.
  void leaveOut(Set<String> categories);

  /// Takes the budget on [category] away; what puts it back, or
  /// null when there was none.
  // Exception to undo rule: a declaration; the editor tells it with 復原.
  void Function()? removeBudget(String category);
}
