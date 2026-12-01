import 'package:expense_tracker/src/core/ledger/models/category.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';

// Review 69, 2 (MEDIUM): the interest of a loan's payment goes under the
// category that loan's interest last went under, not whichever loan was
// paid last; an archived category or a 預定 payment does not decide it.

final _today = DateTime.utc(2026, 10, 20);

Entry _pay(String id, String loan, int day, String category) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, day),
  type: EntryType.transfer,
  amount: 1000,
  account: 'bank',
  to: loan,
  category: transferCategory,
  fee: 100,
  feeAs: category,
);

String? _pick(
  Map<String, Category> categories,
  List<Entry> oldestFirst,
  String loan,
) => loanInterestCategory(
  (name) => categories[name],
  oldestFirst.reversed,
  loan: loan,
  today: _today,
).name;

void main() {
  final categories = {
    '房貸利息': Category('房貸利息', 'coins', 0),
    '車貸利息': Category('車貸利息', 'coins', 0),
  };

  test('R69-2: paying the car loan keeps the car loan\'s interest', () {
    final entries = [
      _pay('c1', 'car', 3, '車貸利息'),
      _pay('h1', 'house', 5, '房貸利息'),
    ];
    expect(_pick(categories, entries, 'car'), '車貸利息');
    expect(_pick(categories, entries, 'house'), '房貸利息');
  });

  test('a loan never paid takes the latest interest of any loan', () {
    final entries = [
      _pay('c1', 'car', 3, '車貸利息'),
      _pay('h1', 'house', 5, '房貸利息'),
    ];
    expect(_pick(categories, entries, 'study'), '房貸利息');
  });

  test('an archived category is passed over', () {
    final kept = {
      ...categories,
      '車貸利息': Category('車貸利息', 'coins', 0, archived: true),
    };
    final entries = [
      _pay('c1', 'car', 3, '車貸利息'),
      _pay('h1', 'house', 5, '房貸利息'),
    ];
    expect(_pick(kept, entries, 'car'), '房貸利息');
    // Nothing else kept: the names list, 利息 made with the save.
    final none = loanInterestCategory(
      (name) => kept[name],
      [_pay('c1', 'car', 3, '車貸利息')],
      loan: 'car',
      today: _today,
    );
    expect((none.name, none.add?.name), ('利息', '利息'));
  });

  test('a payment dated ahead (預定) does not decide it', () {
    final entries = [
      _pay('c1', 'car', 3, '車貸利息'),
      _pay('c2', 'car', 28, '房貸利息'),
    ];
    expect(_pick(categories, entries, 'car'), '車貸利息');
  });
}
