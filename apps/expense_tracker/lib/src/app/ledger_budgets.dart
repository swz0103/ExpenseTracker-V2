import 'package:ledger_budgets/ledger_budgets.dart';

import '../core/ledger/ledger.dart';

/// The book as the budgets module's page reads and changes it
/// ([BudgetBook]), over the app's [ledger]: its budget service (one for
/// the ledger's `budgetSpending`, so a figure is read once), its
/// categories and tags, and its budget commands, each the one place that
/// answer is decided.
final class LedgerBudgets implements BudgetBook {
  const LedgerBudgets(this.ledger);

  final Ledger ledger;

  @override
  BudgetService get service => ledger.budgetSpending.budgetService;

  @override
  List<Category> get spendingCategories =>
      ledger.categories.forEntries(income: false);

  @override
  Category category(String name) => ledger.category(name);

  @override
  List<String> get tags => ledger.nameService.tags;

  @override
  void setBudget(
    String category,
    int limit, {
    int? warning,
    bool? carry,
    bool? investing,
  }) => ledger.budgetCommands.setBudget(
    category,
    limit,
    warning: warning,
    carry: carry,
    investing: investing,
  );

  @override
  // Exception to undo rule: the module's editor tells it with 復原.
  void Function()? removeBudget(String category) {
    // Exception to undo rule: the module's editor tells it with 復原.
    return ledger.budgetCommands.removeBudget(category);
  }

  @override
  DateTime get today => ledger.today;

  @override
  DateTime get firstDay => ledger.reportService.firstDay;

  @override
  int get revision => ledger.revision;

  @override
  List<Budget> get budgets => ledger.budgets.all;

  @override
  Budget budgetFor(String category) => ledger.budgets.forCategory(category);

  @override
  Set<String> get outside => ledger.budgetSpending.outside;

  @override
  void leaveOut(Set<String> categories) =>
      ledger.categoryCommands.leaveOutOfBudget(categories);

  @override
  int expense(int year, int month) => ledger.reportService.expense(year, month);

  @override
  List<Entry> inMonth(int year, int month) =>
      // Exception to as-of-today: the budgets take each through countedOn.
      ledger.entries.inMonth(year, month);

  @override
  Entry? byId(String id) => ledger.entries.byId(id);

  @override
  String? parentOf(String name) => ledger.categories.byName(name).parent;

  @override
  bool operator ==(Object other) =>
      other is LedgerBudgets && identical(other.ledger, ledger);

  @override
  int get hashCode => identityHashCode(ledger);
}
