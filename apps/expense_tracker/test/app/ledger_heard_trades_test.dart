import 'package:expense_tracker/src/app/ledger_captures.dart';
import 'package:expense_tracker/src/app/ledger_heard_trades.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/repositories/market_data_repository.dart'
    show ListsStocks;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';

import '../baseline/baseline_ledger.dart';
import '../support/captures.dart';

final class _Lists implements ListsStocks {
  _Lists(this._names);

  final Map<String, String> Function() _names;

  @override
  Future<Map<String, String>> listedNames() async => _names();
}

/// The trades in shares of 通知匣 on the app's own book: booked, they are
/// what the same trades typed by hand are.
void main() {
  final today = day(2026, 12, 21);
  const held = Holding(
    '9905',
    '持有的那檔',
    shares: 5,
    price: 10,
    cost: 50,
    change: 0,
  );

  Ledger bookOf({
    List<Entry> entries = const [],
    List<Holding> holdings = const [],
  }) => Ledger(
    today: today,
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 1000000),
      Account('cash', '現金', AccountKind.cash, 0),
      Account('usd', '外幣', AccountKind.bank, 0, currency: 'USD'),
      Account('cube', '日常卡', AccountKind.card, 0),
      Account('old', '舊戶', AccountKind.bank, 0, archived: true),
    ],
    categories: starterCategories(),
    entries: entries,
    holdings: holdings,
    budgets: const [],
    recurring: const [],
  );

  Entry typed(
    String id,
    EntryType type,
    DateTime on, {
    String account = 'bank',
    int shares = 1000,
    int amount = 50050,
    int fee = 0,
    int tax = 0,
    String holding = '9901',
    bool dayTrade = false,
  }) => Entry(
    id: id,
    date: on,
    type: type,
    amount: amount,
    account: account,
    category: investmentCategory,
    holding: holding,
    shares: shares,
    fee: fee,
    tax: tax,
    dayTrade: dayTrade,
  );

  List<TradeDraft> draftsIn(LedgerCaptures book, {String? account = 'bank'}) =>
      tradesIn(book, codeOf: book.trades.codeOf, account: account);

  test('booked, they move the account, the shares and the cost as the same '
      'typed by hand', () {
    final held = typed('held', EntryType.buy, day(2026, 12, 1), amount: 40000);
    final heard = bookOf(entries: [held]);
    final byHand = bookOf(entries: [held]);
    heard.captureCommands.hear([
      tradedOf('m.0'),
      tradedOf('m.1', sell: true, shares: 300, amount: 15300, tax: 45),
      tradedOf(
        'm.2',
        sell: true,
        shares: 100,
        amount: 5100,
        tax: 7,
        dayTrade: true,
      ),
    ]);
    final book = LedgerCaptures(heard);
    final undo = book.book([for (final d in draftsIn(book)) d.entry]);
    final on = day(2026, 12, 18);
    for (final e in [
      typed('a', EntryType.buy, on, fee: 20),
      typed(
        'b',
        EntryType.sell,
        on,
        shares: 300,
        amount: 15300,
        fee: 20,
        tax: 45,
      ),
      typed(
        'c',
        EntryType.sell,
        on,
        shares: 100,
        amount: 5100,
        fee: 20,
        tax: 7,
        dayTrade: true,
      ),
    ]) {
      byHand.entryCommands.add(e);
    }
    Object told(Ledger l) => (
      l.balanceService.balance('bank'),
      l.holding('9901')?.shares,
      l.holdings.costBasis,
      l.holdings.realizedGain,
      l.reportService.expense(2026, 12),
    );
    expect(told(heard), told(byHand));
    // 1,000,000 − 40,000 − (50,050 + 20) + (15,300 − 65) + (5,100 − 27).
    expect(heard.balanceService.balance('bank'), 930238);
    expect(heard.holding('9901')?.shares, 1600);

    undo();
    expect({for (final e in heard.entries.all) e.id}, {'held'});
    expect(book.waiting, hasLength(3));
    expect(heard.balanceService.balance('bank'), 960000);
  });

  test('one the book has by hand, in 過往投資 or from a file is marked', () {
    for (final account in ['cash', pastInvestmentsId]) {
      final ledger = bookOf(
        entries: [
          typed('w', EntryType.buy, day(2026, 12, 18), account: account),
        ],
      );
      ledger.captureCommands.hear([tradedOf('m.0')]);
      final draft = draftsIn(LedgerCaptures(ledger)).single;
      expect((draft.known, draft.ticked), (true, false), reason: account);
    }
  });

  test('a sale of more than is held is found before the book refuses it, and '
      'keeps none beside it from being booked', () {
    final ledger = bookOf();
    ledger.captureCommands.hear([
      tradedOf('m.0', sell: true),
      tradedOf('m.1', code: '9902'),
    ]);
    final book = LedgerCaptures(ledger);
    final [sale, buy] = draftsIn(book);
    expect((sale.beyond, sale.ticked, buy.ticked), (true, false, true));
    expect(() => book.book([sale.entry]), throwsA(isA<RecordRefused>()));
    book.book([buy.entry]);
    expect([for (final c in book.waiting) c.id], ['m.0']);
  });

  test('a sale that leaves a later one of the book short is beyond', () {
    final ledger = bookOf(
      entries: [
        typed('held', EntryType.buy, day(2026, 12, 1)),
        typed('sold', EntryType.sell, day(2026, 12, 20)),
      ],
    );
    ledger.captureCommands.hear([tradedOf('m.0', sell: true, shares: 1)]);
    expect(draftsIn(LedgerCaptures(ledger)).single.beyond, isTrue);
  });

  test('they are settled on an account in NT\$ that holds money, and then on '
      'the last one', () {
    final ledger = bookOf();
    final book = LedgerCaptures(ledger);
    expect([for (final a in book.trades.accounts) a.id], ['bank', 'cash']);
    expect(book.trades.lastAccount, isNull);
    ledger.captureCommands.hear([
      tradedOf('m.0', on: day(2026, 12, 17)),
      tradedOf('n.0'),
    ]);
    expect(draftsIn(book, account: null).any((d) => d.ready), isFalse);
    final [first, second] = draftsIn(book, account: 'cash');
    final undo = book.book([first.entry]);
    expect(book.trades.lastAccount, 'cash');
    expect(draftsIn(book, account: null).single.account?.id, 'cash');
    book.book([second.entry.withAccount('bank')]);
    expect(book.trades.lastAccount, 'bank');
    undo();
    expect(book.trades.lastAccount, 'bank');
  });

  test('a stock is known by what it was booked as, or by a holding of that '
      'very name', () async {
    final ledger = bookOf(holdings: const [held]);
    final book = LedgerCaptures(
      ledger,
      names: _Lists(() => {'9901': '台灣範例', '9902': '示範精選高息', '9903': '別的精選'}),
    );
    final trades = book.trades;
    expect(trades.codeOf('台灣範例'), isNull);
    expect(trades.codeOf('持有的那檔'), '9905');
    // Another stock may begin so: the lists are looked in for that.
    expect(trades.codeOf('持有的那檔正2'), isNull);
    expect(await trades.listed({'台灣範例', '示範精選高', '沒有這檔'}), {
      '台灣範例': '9901',
      '示範精選高': '9902',
    });
    ledger.captureCommands.hear([tradedOf('m.0', code: null)]);
    final [draft] = tradesIn(book, codeOf: (_) => '9908', account: 'bank');
    book.book([draft.entry]);
    expect(trades.codeOf('台灣範例'), '9908');
  });

  test(
    'with no lists to be had, no stock is guessed and the fault is kept',
    () async {
      final ledger = bookOf(holdings: const [held]);
      expect(await LedgerCaptures(ledger).trades.listed({'台灣範例'}), isEmpty);
      final trades = LedgerHeardTrades(
        ledger,
        names: _Lists(() => throw const FormatException('no list')),
      );
      expect(await trades.listed({'持有的那檔正2'}), isEmpty);
      // The stocks of the book are still there to choose from.
      expect((await trades.stocks()).codeOf('持有的那檔'), '9905');
      expect(ErrorLog.instance.text, contains('讀取股票名稱'));
    },
  );
}
