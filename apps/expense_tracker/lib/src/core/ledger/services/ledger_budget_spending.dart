import 'package:ledger_entries/model/budget_reads.dart';

import '../models/models.dart';
import '../repositories/budget_repository.dart';
import '../repositories/category_repository.dart';
import '../repositories/entry_repository.dart';
import 'report_service.dart';

/// The ledger as the budgets module's figures read it ([BudgetSpending]):
/// the budgets as kept, all spending of a month from the report service
/// (the one place a month's spending is decided), a month's entries and
/// which category is under which.
final class LedgerBudgetSpending implements BudgetSpending {
  LedgerBudgetSpending({
    required this._entries,
    required this._categories,
    required this._budgets,
    required this._reports,
    required this._today,
    required this._revision,
  });

  final EntryReader _entries;
  final CategoryReader _categories;
  final BudgetReader _budgets;
  final ReportService _reports;
  final DateTime Function() _today;
  final int Function() _revision;

  @override
  DateTime get today => _today();

  @override
  DateTime get firstDay => _reports.firstDay;

  @override
  int get revision => _revision();

  @override
  List<Budget> get budgets => _budgets.all;

  @override
  Budget budgetFor(String category) => _budgets.forCategory(category);

  @override
  Set<String> get outside => {
    for (final c in _categories.all)
      if (c.outsideBudget) c.name,
  };

  @override
  int expense(int year, int month) => _reports.expense(year, month);

  @override
  List<Entry> inMonth(int year, int month) =>
      // Exception to as-of-today: the budgets take each through countedOn.
      _entries.inMonth(year, month);

  @override
  Entry? byId(String id) => _entries.byId(id);

  @override
  String? parentOf(String name) => _categories.byName(name).parent;
}
