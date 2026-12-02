import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}
  @override
  Future<Ledger> load() => throw UnimplementedError();
}

/// 對方還錢 with sums ticked (review 53, 3; probe P1): what is ticked is
/// what is settled, not the oldest.
void main() {
  Entry paidFor(String id, int day, int amount) => Entry(
    id: id,
    date: DateTime.utc(2026, 10, day),
    type: EntryType.transfer,
    amount: amount,
    account: 'bank',
    to: 'ann',
    category: transferCategory,
  );

  Ledger book() => Ledger(
    today: DateTime.utc(2026, 10, 20),
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 100000),
      Account('ann', '阿安', AccountKind.receivable, 0),
    ],
    categories: const [],
    entries: [paidFor('lunch', 1, 300), paidFor('taxi', 2, 200)],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    dataSource: _Nowhere(),
  );

  List<(String, int)> owed(Ledger l) => [
    for (final (e, left) in l.reportService.owedBy('ann')) (e.id, left),
  ];

  test('the taxi ticked and the lunch not: the taxi is settled, the lunch '
      'stays owed in full', () {
    final ledger = book();
    final form = ComposeForm(ledger, type: EntryType.income)
      ..lend(back: true)
      ..to = 'ann'
      ..payAll();
    form.togglePaying('lunch');
    // 300 + 200 owed, the lunch's 300 kept: 200 paid back.
    expect(form.amount, 200);
    final saved = form.buildAll();
    expect(saved.single.settles, ['taxi']);
    for (final e in saved) {
      ledger.entryCommands.add(e);
    }
    expect(owed(ledger), [('lunch', 300)]);
    // Opened again, the form ticks what was kept.
    final again = ComposeForm(
      ledger,
      type: EntryType.transfer,
      editing: ledger.entries.byId(saved.single.id),
    );
    expect(again.paying, {'taxi'});
  });

  test('nothing ticked: the oldest is settled first, as before', () {
    final ledger = book();
    final form = ComposeForm(ledger, type: EntryType.income)
      ..lend(back: true)
      ..to = 'ann'
      ..setAmount(200);
    final saved = form.buildAll();
    expect(saved.single.settles, isEmpty);
    for (final e in saved) {
      ledger.entryCommands.add(e);
    }
    // 200 off the lunch's 300: 100 of it left, and the taxi.
    expect(owed(ledger), [('taxi', 200), ('lunch', 100)]);
  });

  test('a payback larger than what it was ticked against pays the oldest '
      'with the rest', () {
    final ledger = book()
      ..entryCommands.add(
        Entry(
          id: 'back',
          date: DateTime.utc(2026, 10, 5),
          type: EntryType.transfer,
          amount: 250,
          account: 'ann',
          to: 'bank',
          category: transferCategory,
          settles: const ['taxi'],
        ),
      );
    // 200 to the taxi, the other 50 to the lunch: 250 of it left.
    expect(owed(ledger), [('lunch', 250)]);
  });
}
