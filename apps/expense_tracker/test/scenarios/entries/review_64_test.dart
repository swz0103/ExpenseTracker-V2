import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/fx/dated_figures.dart' show DatedFigures, MarketHistory;
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}
  @override
  Future<Ledger> load() => throw UnimplementedError();
}

void main() {
  final day = DateTime.utc(2026, 10, 4);
  Ledger foreign() => Ledger(
    today: day,
    accounts: const [
      Account('usd', '美元', AccountKind.bank, 100000, currency: 'USD'),
      Account('bank', '銀行', AccountKind.bank, 100000),
      Account('amy', 'Amy', AccountKind.receivable, 0, currency: 'USD'),
    ],
    categories: [Category('飲食', 'food', 0xFF5C9A83)],
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    rates: const {'USD': 32.0},
    history: MarketHistory(
      buying: DatedFigures({
        'USD': {BusinessDate(2026, 10, 4): 32.0},
      }),
    ),
    dataSource: _Nowhere(),
  );

  test('R64-1: re-saving a foreign 代墊 group unchanged keeps own home', () {
    final ledger = foreign();
    final form = ComposeForm(ledger, type: EntryType.expense)
      ..category = '飲食'
      ..account = 'usd'
      ..setAmount(10000)
      ..lendTo(['amy']);
    ledger.entryCommands.save(form.buildAll());
    Entry own() =>
        ledger.entries.all.firstWhere((e) => e.type == EntryType.expense);
    expect((own().amount, own().home), (5000, 1600));
    for (var i = 0; i < 3; i++) {
      final again = ComposeForm(
        ledger,
        type: EntryType.expense,
        editing: own(),
      );
      ledger.entryCommands.save(again.buildAll(), replacing: again.openedIds);
    }
    expect(own().home, 1600);
  });

  test('R64-2: 全部還款 then switching 收款帳戶 to the US\$ account', () {
    final ledger = foreign()
      ..entryCommands.add(
        Entry(
          id: 'dinner',
          date: day,
          type: EntryType.transfer,
          amount: 12500,
          account: 'usd',
          to: 'amy',
        ),
      );
    final form = ComposeForm(ledger, type: EntryType.income)
      ..lend(back: true)
      ..account = 'bank'
      ..to = 'amy'
      ..payAll();
    expect(form.amount, 4000);
    form.receiveInto('usd');
    final e = form.build();
    expect(e.amount, 12500, reason: 'Amy owes US\$125.00');
  });

  test('R64-2b: 全部還款 into US\$ then switching to the NT\$ account', () {
    final ledger = foreign()
      ..entryCommands.add(
        Entry(
          id: 'dinner',
          date: day,
          type: EntryType.transfer,
          amount: 12500,
          account: 'usd',
          to: 'amy',
        ),
      );
    final form = ComposeForm(ledger, type: EntryType.income)
      ..lend(back: true)
      ..account = 'usd'
      ..to = 'amy'
      ..payAll();
    form.receiveInto('bank');
    final e = form.build();
    expect((e.amount, e.received), (12500, 4000));
  });
}
