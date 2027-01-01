import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/model/budget.dart';
import 'package:ledger_entries/model/budget_reads.dart';
import 'package:test/test.dart';

/// A book of one budget and no entries, read as the budgets' figures read
/// one.
final class _OneBudget implements BudgetSpending {
  @override
  DateTime get today => DateTime.utc(2026, 10, 15);

  @override
  DateTime get firstDay => DateTime.utc(2026, 9);

  @override
  int get revision => 1;

  @override
  List<Budget> get budgets => const [Budget(allSpending, 3000)];

  @override
  Budget budgetFor(String category) => budgets.firstWhere(
    (b) => b.category == category,
    orElse: () => Budget(category, 0),
  );

  @override
  Set<String> get outside => const {};

  @override
  int expense(int year, int month) => 0;

  @override
  List<Entry> inMonth(int year, int month) => const [];

  @override
  Entry? byId(String id) => null;

  @override
  String? parentOf(String name) => null;
}

void main() {
  test('the port the budgets read the book through is shared with the '
      'records it reads', () {
    final BudgetSpending book = _OneBudget();
    expect(book.budgetFor(allSpending).limit, 3000);
    expect(book.budgetFor('飲食').limit, 0);
    expect(book.inMonth(2026, 10), isEmpty);
    expect(book.byId('a'), isNull);
    expect(book.parentOf('早餐'), isNull);
    expect((book.expense(2026, 10), book.revision), (0, 1));
    expect(book.today.isAfter(book.firstDay), isTrue);
  });
}
