import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/app/ledger_past_trades.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/repositories/market_data_repository.dart'
    show ListsStocks;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/ledger_investments.dart'
    show StatementFound, StatementLocked, isKeptSplit;
import 'package:storage/storage.dart';

import '../baseline/baseline_ledger.dart';
import '../core/ledger/services/worth_trend_test.dart'
    show checkPeriod, startsOf, trendOf;
import '../support/past_book.dart' show PastFiles, lockedStatement;
import '../support/seeded_book.dart' show generate;

final class _Listed implements ListsStocks {
  @override
  Future<Map<String, String>> listedNames() async => const {
    '2330': '台灣積體電路',
    '00878': '國泰永續高股息',
  };
}

/// 過往投資 on the app's own book: held like any other shares and counted
/// in the net worth, while no balance, no month and no list moves.
void main() {
  final today = day(2026, 10, 31);

  Entry trade(
    String id,
    EntryType type,
    String code,
    int shares,
    int amount,
    DateTime day, {
    String account = pastInvestmentsId,
    int fee = 0,
    int tax = 0,
    EntryMark? mark,
    bool split = false,
  }) => Entry(
    id: id,
    date: day,
    type: type,
    amount: amount,
    account: account,
    category: investmentCategory,
    holding: code,
    shares: shares,
    fee: fee,
    tax: tax,
    mark: mark,
    split: split,
  );

  Ledger book({
    List<Entry> entries = const [],
    DateTime? on,
    DateTime Function()? clock,
  }) => Ledger(
    today: on ?? today,
    clock: clock,
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 500000),
      Account('card', '信用卡', AccountKind.card, 0, closingDay: 20, dueDay: 5),
    ],
    categories: [
      Category('飲食', 'food', 0xFF111111),
      Category('薪水', 'salary', 0xFF222222, income: true),
    ],
    entries: [
      entryOf(
        'pay',
        day(2026, 9, 5),
        EntryType.income,
        60000,
        'bank',
        category: '薪水',
      ),
      entryOf(
        'eat',
        day(2026, 10, 3),
        EntryType.expense,
        1200,
        'bank',
        category: '飲食',
        merchant: '早餐店',
      ),
      entryOf(
        'buy',
        day(2026, 10, 6),
        EntryType.buy,
        100000,
        'bank',
        category: investmentCategory,
        holding: '2330',
        shares: 100,
      ),
      ...entries,
    ],
    holdings: const [
      Holding('2330', '台積電', shares: 0, price: 1000, cost: 0, change: 0),
      Holding('0050', '元大台灣50', shares: 0, price: 60, cost: 0, change: 0),
    ],
    budgets: const [],
    recurring: const [],
  );

  /// All a book says of its money but what is held: each balance, each
  /// month, the lists, what was spent on whom, and the first day.
  Map<String, Object?> moneyOf(Ledger l) => {
    for (final a in l.accounts.all) a.id: l.balanceService.balance(a.id),
    for (var m = 1; m <= 12; m++) ...{
      '$m': [
        l.reportService.income(2026, m),
        l.reportService.expense(2026, m),
        l.reportService.dividends(2026, m),
        for (final e in l.entries.inMonth(2026, m)) e.id,
      ],
    },
    'shops': l.reportService.merchantsBetween(day(2020, 1, 1), l.today),
    'first': l.entries.firstDate,
    'months': [
      for (final month in l.entries.newestMonths) [for (final e in month) e.id],
    ],
    'accounts': [for (final a in l.accounts.all) a.id],
    'of accounts': {
      for (final a in l.accounts.all)
        a.id: [for (final e in l.balanceService.entriesOf(a.id)) e.id],
    },
    'review': l.recordsNeedingReview().length,
  };

  int worth(Ledger l) => l.balanceService.netWorthAt(l.today);

  test('only the shares and the net worth move, and 復原 takes all back', () {
    final l = book();
    final was = moneyOf(l);
    final before = worth(l);
    final past = LedgerPastTrades(l);
    final undo = past.keep([
      trade('p1', EntryType.buy, '2330', 1000, 500000, day(2021, 3, 2)),
      trade(
        'p2',
        EntryType.sell,
        '2330',
        400,
        260000,
        day(2024, 5, 6),
        fee: 100,
        tax: 780,
      ),
      trade('p3', EntryType.buy, '0050', 10, 500, day(2026, 10, 7)),
    ]);
    // 600 more of 2330 at 1,000 each, and 10 of 0050 at 60.
    expect(worth(l) - before, 600 * 1000 + 10 * 60);
    expect(l.holding('2330')!.shares, 700);
    expect(moneyOf(l), was);
    // No record of the book: searching finds none of them.
    expect(l.searchService.search('過往投資'), isEmpty);
    expect(l.searchService.search('500,000'), isEmpty);
    // Nor is one in the months, which a CSV is written from.
    final records = l.entries.newestMonths.expand((month) => month);
    expect({for (final e in records) e.id}, {'pay', 'eat', 'buy'});
    expect([for (final e in past.written) e.id], ['p3', 'p2', 'p1']);
    expect(past.sharesOf('2330'), 600);
    // Taken away and brought back, they are no record either.
    final back = past.keep(const [], replacing: const ['p3']);
    back();
    expect(moneyOf(l), was);
    undo();
    expect(worth(l), before);
    expect(moneyOf(l), was);
    expect(past.written, isEmpty);
    expect(l.entries.all.map((e) => e.id), ['pay', 'eat', 'buy']);
  });

  test('its account answers by its id and is in no list', () {
    final l = book();
    expect(l.account(pastInvestmentsId).name, '過往投資');
    expect(l.accounts.contains(pastInvestmentsId), isTrue);
    expect(l.accounts.byId(pastInvestmentsId)!.inNetWorth, isFalse);
    expect(l.accounts.all.map((a) => a.id), ['bank', 'card']);
  });

  test('a past sale of more shares than there were is refused whole', () {
    final l = book();
    expect(
      () => LedgerPastTrades(l).keep([
        trade('p1', EntryType.buy, '2330', 100, 50000, day(2021, 3, 2)),
        trade('p2', EntryType.sell, '2330', 200, 120000, day(2022, 3, 2)),
      ]),
      throwsA(isA<RecordRefused>()),
    );
    expect(l.entries.length, 3);
  });

  test('a later sale in the book can sell past shares, so they stay', () {
    final l = book();
    final past = LedgerPastTrades(l)
      ..keep([
        trade('p1', EntryType.buy, '2330', 1000, 500000, day(2021, 3, 2)),
      ]);
    l.entryCommands.add(
      trade(
        's',
        EntryType.sell,
        '2330',
        900,
        900000,
        day(2026, 10, 9),
        account: 'bank',
      ),
    );
    expect(past.sharesOf('2330'), 200);
    expect(
      () => past.keep(const [], replacing: const ['p1']),
      throwsA(isA<RecordRefused>()),
    );
    expect(past.written.single.id, 'p1');
  });

  group('a split since', () {
    // 0050 was split one to four on 2025-06-18.
    test('is kept beside the trades it changes, and goes with them', () {
      final l = book();
      final past = LedgerPastTrades(
        l,
      )..keep([trade('a', EntryType.buy, '0050', 100, 14000, day(2024, 1, 5))]);
      expect(past.splitsOf('0050').single.shares, 300);
      expect(l.holding('0050')!.shares, 400);
      expect(past.written.single.shares, 100);
      // More bought before it: the one split grows.
      past.keep([trade('b', EntryType.buy, '0050', 50, 7000, day(2024, 2, 5))]);
      expect(past.splitsOf('0050').single.shares, 450);
      expect(l.holding('0050')!.shares, 600);
      final undo = past.keep(const [], replacing: const ['a', 'b']);
      expect(past.splitsOf('0050'), isEmpty);
      expect(l.entries.length, 3);
      undo();
      expect(l.holding('0050')!.shares, 600);
      expect([for (final e in past.written) e.id], ['b', 'a']);
    });

    test('of par value is made up for in trades written now, and changes '
        'none a book already had', () {
      // 5904 was cut into ten on 2026-08-10.
      final had = book(
        entries: [
          trade('a', EntryType.buy, '5904', 100, 70000, day(2025, 1, 6)),
        ],
      );
      LedgerPastTrades.catchUp(had);
      expect(had.holding('5904')!.shares, 100);
      LedgerPastTrades(
        had,
      ).keep([trade('b', EntryType.buy, '5904', 50, 36000, day(2025, 2, 6))]);
      expect(had.holding('5904')!.shares, 150);

      final fresh = book();
      final past = LedgerPastTrades(fresh);
      final undo = past.keep([
        trade('a', EntryType.buy, '5904', 100, 70000, day(2025, 1, 6)),
      ]);
      expect(past.splitsOf('5904').single.shares, 900);
      expect(fresh.holding('5904')!.shares, 1000);
      expect(fresh.holding('5904')!.cost, 70000);
      // Opened again it stands, and one more bought before it joins.
      LedgerPastTrades.catchUp(fresh);
      expect(fresh.holding('5904')!.shares, 1000);
      past.keep([
        trade('b', EntryType.buy, '5904', 50, 36000, day(2025, 2, 6)),
      ]);
      expect(fresh.holding('5904')!.shares, 1500);
      past.keep(const [], replacing: const ['b']);
      undo();
      expect(fresh.holding('5904')?.shares ?? 0, 0);
      expect(past.splitsOf('5904'), isEmpty);
    });

    test('comes as the book opens on a day after it', () {
      var now = day(2025, 6, 10);
      final l = book(
        entries: [
          trade('a', EntryType.buy, '0050', 100, 14000, day(2024, 1, 5)),
        ],
        on: now,
        clock: () => now,
      );
      LedgerPastTrades.catchUp(l);
      expect(l.entries.all.where(isKeptSplit), isEmpty);
      now = day(2025, 6, 18);
      l.checkDay();
      LedgerPastTrades.catchUp(l);
      expect(l.entries.all.where(isKeptSplit).single.shares, 300);
      // Nothing to change the second time.
      final kept = l.entries.all;
      LedgerPastTrades.catchUp(l);
      expect(l.entries.all, kept);
    });

    test('one the person has written by hand since takes its place', () {
      final l = book();
      final past = LedgerPastTrades(
        l,
      )..keep([trade('a', EntryType.buy, '0050', 100, 14000, day(2024, 1, 5))]);
      l.entryCommands.save(
        [
          trade(
            'mine',
            EntryType.dividend,
            '0050',
            300,
            0,
            day(2025, 6, 18),
            account: 'bank',
            split: true,
          ),
        ],
        replacing: [for (final e in past.splitsOf('0050')) e.id],
      );
      LedgerPastTrades.catchUp(l);
      expect(past.splitsOf('0050'), isEmpty);
      expect(l.holding('0050')!.shares, 400);
    });
  });

  group('the day of shares whose day is not remembered', () {
    test('is after the last split, so they are today\'s shares', () {
      final l = book();
      final past = LedgerPastTrades(l);
      final at = past.undatedDayOf('0050');
      expect(at, day(2025, 6, 19));
      past.keep([
        trade(
          'u',
          EntryType.buy,
          '0050',
          400,
          20000,
          at,
          mark: EntryMark.undated,
        ),
      ]);
      expect(past.splitsOf('0050'), isEmpty);
      expect(l.holding('0050')!.shares, 400);
    });

    test('is before the book began when nothing changed them', () {
      expect(LedgerPastTrades(book()).undatedDayOf('2330'), day(2026, 9, 4));
    });
  });

  test('why the net worth moved still adds up, whatever was bought when', () {
    for (var seed = 1; seed <= 4; seed++) {
      final (:ledger, log: _, made: _) = generate(seed, 120);
      final random = Random(seed);
      LedgerPastTrades(ledger).keep([
        for (var i = 0; i < 6; i++)
          trade(
            'p$i',
            EntryType.buy,
            i.isEven ? '2330' : '9904',
            100 + random.nextInt(900),
            10000 + random.nextInt(90000),
            day(2026, 1 + random.nextInt(10), 1 + random.nextInt(28)),
          ),
        trade(
          'ps',
          EntryType.sell,
          '9904',
          50,
          4000,
          day(2026, 10, 30),
          fee: 20,
          tax: 12,
        ),
      ]);
      final trend = trendOf(ledger);
      for (final from in startsOf(trend)) {
        checkPeriod(ledger, trend, from);
      }
    }
  });

  test('the store keeps them, and a book opened again says the same', () async {
    final folder = Directory.systemTemp.createTempSync('past-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/ledger.db');
    final key = StorageKey.random();
    final clock = FixedClock(UtcInstant(DateTime.utc(2026, 10, 31, 4)));
    final store = EncryptedDatabase.open(file, key);
    final l = await SqlLedgerDataSource(store, clock: clock).load();
    final bank = l.accounts.all.last.id;
    LedgerPastTrades(l).keep([
      trade('a', EntryType.buy, '0050', 100, 14000, day(2024, 1, 5)),
      trade(
        'u',
        EntryType.buy,
        '2330',
        10,
        9000,
        day(2026, 1, 1),
        mark: EntryMark.undated,
      ),
    ]);
    await l.settled;
    expect(l.problem.value, isNull);
    store.close();

    final opened = EncryptedDatabase.open(file, key);
    addTearDown(opened.close);
    final again = await SqlLedgerDataSource(opened, clock: clock).load();
    final past = LedgerPastTrades(again);
    expect([for (final e in past.written) e.id], ['u', 'a']);
    expect(past.written.first.isUndated, isTrue);
    expect(past.splitsOf('0050').single.shares, 300);
    expect(again.holding('0050')!.shares, 400);
    expect(again.balanceService.balance(bank), 0);
    expect(
      again.accounts.all.map((a) => a.id),
      isNot(contains(pastInvestmentsId)),
    );
    expect(again.entries.firstDate, isNull);
    expect(again.integrityService.problems(), isEmpty);
  });

  test('a name is the book\'s own first, then the exchanges\'', () async {
    final names = await LedgerPastTrades(book(), listed: _Listed()).stocks();
    expect(names.names['2330'], '台積電');
    expect(names.names['00878'], '國泰永續高股息');
    final alone = await LedgerPastTrades(book()).stocks();
    expect(alone.names['00878'], isNull);
  });

  test('statements are chosen and read away from the screen', () async {
    final none = LedgerPastTrades(book());
    expect(none.choosesFiles, isFalse);
    expect(await none.chooseFiles(), isNull);

    final past = LedgerPastTrades(
      book(),
      files: PastFiles([
        utf8.encode('日期,代號,買賣,股數,單價\n2025/4/1,2330,買,1000,900\n'),
        lockedStatement,
      ]),
    );
    expect(past.choosesFiles, isTrue);
    final files = (await past.chooseFiles())!;
    final read = await past.read([files.first]);
    expect((read as StatementFound).statement.trades.single.shares, 1000);
    expect(await past.read([files.last]), isA<StatementLocked>());
  });
}
