import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import.dart';

void main() {
  test('what an import changes the book by, by currency, NT\$ first; a '
      'choice of it keeps only the accounts and categories its entries '
      'use', () {
    Entry e(String id, EntryType type, String account, {String? to}) => Entry(
      id: id,
      date: DateTime.utc(2026, 10, 3),
      type: type,
      amount: 100,
      account: account,
      to: to,
      category: id,
    );
    final found = Import(
      [
        e('a', EntryType.expense, 'new'),
        e('b', EntryType.income, 'cash'),
        e('c', EntryType.transfer, 'cash', to: 'new'),
      ],
      1,
      accounts: [Account('new', '美元', AccountKind.bank, 0, currency: 'USD')],
      categories: [Category('a', 'other', 1), Category('z', 'other', 1)],
    );
    expect(found.totals((_) => homeCode), {homeCode: 100, 'USD': -100});
    // In and out apart; what only moves between accounts is in neither.
    expect(found.flows((_) => homeCode), {
      'USD': (gained: 0, spent: 100),
      homeCode: (gained: 100, spent: 0),
    });
    final b = found.only({1});
    expect(b.entries.single.id, 'b');
    expect(b.accounts, isEmpty);
    expect(b.categories, isEmpty);
    expect(found.only({2}).accounts.single.id, 'new');
  });
}
