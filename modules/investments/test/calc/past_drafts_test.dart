import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/calc/past_drafts.dart';
import 'package:ledger_investments/src/calc/statement.dart';
import 'package:ledger_investments/src/calc/stock_names.dart';

void main() {
  final day = DateTime.utc(2025, 3, 10);
  StatementTrade trade({
    String name = '示範高股息',
    String? code,
    int shares = 1000,
    bool sell = false,
    bool agrees = true,
  }) => StatementTrade(
    day: day,
    sell: sell,
    name: name,
    code: code,
    shares: shares,
    amount: 41350,
    fee: 20,
    tax: sell ? 41 : 0,
    agrees: agrees,
  );
  Entry booked({DateTime? on, int amount = 41350}) => pastTrade(
    id: 'b',
    type: EntryType.buy,
    code: '00999',
    shares: 1000,
    day: on,
    undated: () => DateTime.utc(2020),
    amount: amount,
  );

  List<StatementRow> rows(
    List<StatementTrade> trades, {
    List<Entry> book = const [],
    Map<String, String> told = const {},
  }) => statementRows(
    Statement(trades),
    names: StockNames(const {'00999': '示範高股息'}),
    told: told,
    tradesOf: (code) => [
      for (final e in book)
        if (e.holding == code) e,
    ],
  );

  test('a name is a code by the list, or by what the person said', () {
    final found = rows(
      [trade(), trade(name: '別的'), trade(name: '說過的'), trade(code: '2330')],
      told: const {'說過的': '1101'},
    );
    expect(found.map((r) => r.code), ['00999', null, '1101', '2330']);
    expect(found.map((r) => r.ready), [true, false, true, true]);
  });

  test('each trade of the book stands for one row', () {
    final found = rows([trade(), trade()], book: [booked(on: day)]);
    expect(found.map((r) => r.known), [true, false]);
    // Told by its shares and sum where the day was not remembered, and
    // though it was typed with its fee, or at a rounded price.
    expect(rows([trade()], book: [booked(amount: 41370)]).single.known, isTrue);
    expect(
      rows([trade()], book: [booked(on: day, amount: 41763)]).single.known,
      isTrue,
    );
    expect(
      rows([trade()], book: [booked(on: day, amount: 41764)]).single.known,
      isFalse,
    );
    expect(
      rows(
        [trade()],
        book: [booked(on: DateTime.utc(2025, 3, 11))],
      ).single.known,
      isFalse,
    );
    expect(rows([trade(sell: true)], book: [booked()]).single.known, isFalse);
  });

  test('one whose sums differ is not ticked to begin with', () {
    expect(rows([trade(agrees: false)]).single.ready, isFalse);
  });

  test('the rows become trades of no account of the person', () {
    var id = 0;
    final made = statementEntries(
      rows([trade(), trade(sell: true, shares: 5), trade(name: '別的')]),
      newId: () => 'n${id++}',
    );
    expect(made, hasLength(2));
    final [buy, sell] = made;
    expect((buy.id, buy.type, buy.date), ('n0', EntryType.buy, day));
    expect(
      (buy.holding, buy.shares, buy.amount, buy.fee),
      ('00999', 1000, 41350, 20),
    );
    expect((sell.type, sell.tax), (EntryType.sell, 41));
    expect(made.every((e) => e.isPast && !e.isUndated), isTrue);
    expect(booked().isUndated, isTrue);
  });
}
