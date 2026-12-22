import 'dart:math';

import 'package:core/time/utc_days.dart' show monthsAfter;
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/ledger_reports.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/services/worth_trend.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';
import '../../../support/fuzz.dart';
import '../../../support/random_book.dart';
import '../../../support/seeded_book.dart' show generate;

WorthTrend trendOf(Ledger ledger) => WorthTrend(
  balances: ledger.balanceService,
  today: ledger.today,
  entries: ledger.entries,
  accounts: ledger.accounts,
  market: ledger.marketData,
  remember: ledger.remember,
);

/// The days the page's segments start from.
List<DateTime> startsOf(WorthTrend trend) => [
  for (final months in [1, 3, 6, 12]) monthsAfter(trend.today, -months),
  trend.start,
];

/// What of the purchases in instalments was spent by [day] and not yet
/// billed at its end, on the accounts the net worth counts.
int unbilled(Ledger ledger, DateTime day) {
  var left = 0;
  for (final e in countedOn(ledger.entries.all, day)) {
    if (e.installments < 2 || e.type != EntryType.expense) continue;
    final card = ledger.account(e.account);
    if (!card.inNetWorth || card.foreign) continue;
    left += card.stillToBill(e, ledger.entries.refundsOf(e.id), day);
  }
  return left;
}

/// The parts of [trend] since [from] add up to what the one net worth did,
/// and each says what it names.
void checkPeriod(Ledger ledger, WorthTrend trend, DateTime from) {
  final at = 'since $from';
  final period = trend.since(from);
  final balances = ledger.balanceService;
  final moved = balances.netWorthAt(ledger.today) - balances.netWorthAt(from);
  expect(period.moved, moved, reason: at);
  expect(period.change.total, moved, reason: 'the parts, $at');
  expect(
    period.change.instalments,
    unbilled(ledger, ledger.today) - unbilled(ledger, from),
    reason: 'instalments, $at',
  );
  expect(period.points.first.day, from, reason: at);
  expect(period.points.last.day, ledger.today, reason: at);
  for (final (i, p) in period.points.indexed) {
    expect(p.value, balances.netWorthAt(p.day), reason: '${p.day}');
    if (i > 0) expect(p.day.isAfter(period.points[i - 1].day), isTrue);
  }
  if (!ledger.accounts.all.any((a) => a.foreign)) {
    expect(period.change.exchange, 0, reason: at);
  }
  if (ledger.accounts.all.every((a) => a.inNetWorth && !a.foreign)) {
    expect(period.change.uncounted, 0, reason: at);
  }
}

void main() {
  for (var seed = 0; seed < fuzzSeeds * 4; seed++) {
    test('random book $seed: the parts add up to exactly what the net '
        'worth did, from every start and on any day', () {
      final random = Random(20261222 + seed);
      final today = DateTime.utc(2026, 10, 1 + random.nextInt(60));
      final ledger = randomLedger(random, today);
      final trend = trendOf(ledger);
      for (final from in [
        ...startsOf(trend),
        for (var i = 0; i < 6; i++)
          today.subtract(Duration(days: 1 + random.nextInt(230))),
      ]) {
        checkPeriod(ledger, trend, from);
      }
    });
  }

  for (var seed = 1; seed <= fuzzSeeds; seed++) {
    test('written book $seed: refunds, instalments, foreign money and '
        'trades; after a delete, bringing it back and a new entry the parts still '
        'add up, on the figures the reports show', () {
      final (:ledger, :log, made: _) = generate(seed, 160);
      final trend = trendOf(ledger);
      final reports = LedgerReports(ledger);
      void check() {
        for (final from in startsOf(trend)) {
          checkPeriod(ledger, trend, from);
          // 收支結餘 is the reports' income less spending of the same
          // days: every account of these books counts.
          final tally = reports.tallyBetween(
            from.add(const Duration(days: 1)),
            ledger.today,
          );
          expect(
            trend.since(from).change.saved,
            tally.income - tally.expense,
            reason: 'saved since $from',
          );
        }
      }

      check();
      final gone = log.lastWhere(
        (e) => ledger.entries.refundsOf(e.id).isEmpty && !e.isInvestment,
      );
      ledger.entryCommands.remove(gone.id);
      check();
      ledger.entryCommands.add(gone);
      check();
      ledger.entryCommands.add(
        entryOf('new', ledger.today, EntryType.expense, 777, 'cash'),
      );
      check();
    });
  }

  test('the demo book: the figure of 帳戶 and of the report, the same day', () {
    final ledger = demoLedger();
    final trend = trendOf(ledger);
    final reports = LedgerReports(ledger);
    for (final from in startsOf(trend)) {
      checkPeriod(ledger, trend, from);
      final period = trend.since(from);
      expect(period.now.net, ledger.balanceService.netWorth(ledger.today).net);
      for (final p in period.points) {
        expect(p.value, reports.netWorthAt(p.day));
      }
    }
    for (final p in trend.months) {
      expect(p.value, reports.netWorthAt(p.day));
    }
  });

  group('each part holds what it names', () {
    final today = day(2026, 10, 20);
    final from = day(2026, 9, 20);
    const bank = Account('bank', '銀行', AccountKind.bank, 100000);
    WorthChange changeOf(List<Entry> entries, {List<Account>? accounts}) {
      final ledger = ledgerOf(
        today: today,
        accounts: accounts ?? const [bank],
        entries: entries,
        rates: const {'USD': 32.0},
      );
      checkPeriod(ledger, trendOf(ledger), from);
      return trendOf(ledger).since(from).change;
    }

    test('income, spending and a fee are saved; 對帳 is its own; what is '
        'dated ahead or before counts nowhere', () {
      final change = changeOf(
        [
          entryOf('old', day(2026, 9, 20), EntryType.income, 9000, 'bank'),
          entryOf('pay', day(2026, 9, 21), EntryType.income, 50000, 'bank'),
          entryOf('eat', day(2026, 10, 2), EntryType.expense, 1200, 'bank'),
          entryOf(
            'move',
            day(2026, 10, 3),
            EntryType.transfer,
            3000,
            'bank',
            to: 'cash',
            fee: 15,
          ),
          Entry(
            id: 'fix',
            date: day(2026, 10, 4),
            type: EntryType.expense,
            amount: 340,
            account: 'cash',
            mark: EntryMark.reconciliation,
          ),
          entryOf('next', day(2026, 10, 21), EntryType.expense, 800, 'bank'),
        ],
        accounts: const [bank, Account('cash', '現金', AccountKind.cash, 500)],
      );
      expect(change.saved, 50000 - 1200 - 15);
      expect(change.reconciled, -340);
      expect(change.total, 50000 - 1200 - 15 - 340);
      expect(
        (change.prices, change.exchange, change.instalments, change.uncounted),
        (0, 0, 0, 0),
      );
    });

    test('a purchase in instalments is spent whole, and what the card has '
        'not billed is said apart', () {
      final change = changeOf(
        [
          entryOf(
            'tv',
            day(2026, 10, 2),
            EntryType.expense,
            12000,
            'card',
            installments: 12,
          ),
        ],
        accounts: const [
          bank,
          Account('card', '卡', AccountKind.card, 0, closingDay: 5, dueDay: 20),
        ],
      );
      expect(change.saved, -12000);
      expect(change.instalments, 11000);
      expect(change.total, -1000);
    });

    test('money lent or borrowed moves nothing; money to an account left '
        'out is said apart', () {
      final change = changeOf(
        [
          entryOf(
            'lend',
            day(2026, 10, 1),
            EntryType.transfer,
            700,
            'bank',
            to: 'amy',
          ),
          entryOf(
            'loan',
            day(2026, 10, 1),
            EntryType.transfer,
            50000,
            'loan',
            to: 'bank',
          ),
          entryOf(
            'gift',
            day(2026, 10, 5),
            EntryType.transfer,
            2000,
            'bank',
            to: 'kid',
          ),
          entryOf('toy', day(2026, 10, 6), EntryType.expense, 300, 'kid'),
        ],
        accounts: const [
          bank,
          Account('amy', '小美', AccountKind.receivable, 0),
          Account('loan', '信貸', AccountKind.loan, 0),
          Account('kid', '小孩', AccountKind.bank, 0, inNetWorth: false),
        ],
      );
      expect(change.uncounted, -2000);
      expect((change.saved, change.total), (0, -2000));
    });

    test('foreign money: what it was worth when it moved is saved, what '
        'the rate did since is apart', () {
      final change = changeOf(
        [
          // US$100 for NT$3,000, worth 3,200 at today's rate; US$10 spent
          // at NT$310.
          entryOf(
            'buy',
            day(2026, 10, 1),
            EntryType.transfer,
            3000,
            'bank',
            to: 'usd',
            received: 10000,
          ),
          entryOf(
            'eat',
            day(2026, 10, 2),
            EntryType.expense,
            1000,
            'usd',
            home: 310,
          ),
        ],
        accounts: const [
          bank,
          Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
        ],
      );
      expect(change.saved, -310);
      // 90 dollars worth 2,880; 3,000 - 310 = 2,690 went in.
      expect(change.exchange, 2880 - 2690);
      expect(change.total, 2880 - 3000);
    });

    test('a foreign account with no rate counts nowhere, as in the net '
        'worth', () {
      final change = changeOf(
        [
          entryOf(
            'eat',
            day(2026, 10, 2),
            EntryType.expense,
            1000,
            'gbp',
            home: 400,
          ),
        ],
        accounts: const [
          bank,
          Account('gbp', '英鎊', AccountKind.bank, 90000, currency: 'GBP'),
        ],
      );
      expect((change.saved, change.exchange, change.total), (0, 0, 0));
    });

    test('shares: what they gained is the prices, a trade its fee', () {
      final ledger = Ledger(
        today: today,
        accounts: const [bank],
        categories: const [],
        entries: [
          entryOf(
            'buy',
            day(2026, 10, 1),
            EntryType.buy,
            50000,
            'bank',
            holding: '2330',
            shares: 100,
            fee: 71,
          ),
          entryOf(
            'div',
            day(2026, 10, 9),
            EntryType.dividend,
            450,
            'bank',
            holding: '2330',
          ),
        ],
        holdings: const [
          Holding('2330', '台積電', shares: 0, price: 520, cost: 0, change: 0),
        ],
        budgets: const [],
        recurring: const [],
      );
      checkPeriod(ledger, trendOf(ledger), from);
      final change = trendOf(ledger).since(from).change;
      expect(change.prices, 2000 - 71);
      expect(change.saved, 450);
      // Bought in these days: none was held when they started.
      expect(change.unpriced, 0);
      // From after it was bought, with no close kept that early: what it
      // moved is not known, and said so.
      final later = trendOf(ledger).since(day(2026, 10, 5)).change;
      expect((later.prices, later.unpriced), (0, 1));
    });
  });

  group('the line', () {
    test('全部 starts the day before the first entry, a month back for a '
        'younger or an empty book', () {
      final today = day(2026, 10, 20);
      Ledger book(List<Entry> entries) =>
          ledgerOf(today: today, entries: entries);
      Entry on(DateTime date) =>
          entryOf('a', date, EntryType.income, 100, 'bank');
      expect(trendOf(book([on(day(2025, 3, 2))])).start, day(2025, 3, 1));
      expect(trendOf(book([on(day(2026, 10, 2))])).start, day(2026, 9, 20));
      expect(trendOf(book([on(day(2026, 12, 2))])).start, day(2026, 9, 20));
      expect(trendOf(book(const [])).start, day(2026, 9, 20));
    });

    test('a point each day, each week or each month, never hundreds', () {
      final today = day(2026, 10, 20);
      final ledger = ledgerOf(
        today: today,
        entries: [
          entryOf('a', day(2016, 11, 2), EntryType.income, 100, 'bank'),
        ],
      );
      final trend = trendOf(ledger);
      int points(DateTime from) => trend.since(from).points.length;
      expect(points(monthsAfter(today, -1)), 31);
      expect(points(monthsAfter(today, -3)), 93);
      expect(points(monthsAfter(today, -12)), lessThan(60));
      expect(points(trend.start), lessThan(125));
      expect(trend.since(trend.start).points, trend.months);
    });
  });

  group('the pace', () {
    final today = day(2026, 10, 20);
    WorthPace? paceOf(List<(DateTime, int)> income) => trendOf(
      ledgerOf(
        today: today,
        entries: [
          for (final (i, (date, amount)) in income.indexed)
            entryOf('$i', date, EntryType.income, amount, 'bank'),
        ],
      ),
    ).pace;

    test('over the last year, or the whole months of a younger book', () {
      final year = paceOf([
        (day(2024, 1, 5), 900000),
        (day(2026, 2, 1), 120000),
      ])!;
      expect((year.months, year.change, year.perMonth), (12, 120000, 10000));
      expect(year.monthsFor(30000), 3);
      expect(year.monthsFor(30001), 4);
      final young = paceOf([(day(2026, 7, 5), 500), (day(2026, 9, 30), 9000)])!;
      expect((young.months, young.change), (3, 9000));
    });

    test('none for a book not a month old; no months to say when it does '
        'not grow', () {
      expect(paceOf(const []), isNull);
      expect(paceOf([(day(2026, 10, 1), 500)]), isNull);
      final still = paceOf([(day(2025, 1, 1), 500)])!;
      expect(still.change, 0);
      expect(still.monthsFor(1000), isNull);
    });
  });
}
