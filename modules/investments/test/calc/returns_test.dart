import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/calc/dividend_outlook.dart';
import 'package:ledger_investments/src/calc/returns.dart';

import '../support/fake_investments.dart';

void main() {
  test('xirr: none for fewer than two flows or flows of one sign', () {
    final day = DateTime.utc(2026);
    expect(xirr([(day, -100)]), isNull);
    expect(xirr([(day, -100), (day.add(const Duration(days: 1)), -1)]), isNull);
    expect(xirr([(day, 100), (day.add(const Duration(days: 1)), 1)]), isNull);
    // Ten per cent over a year.
    final rate = xirr([(day, -1000), (DateTime.utc(2027), 1100)])!;
    expect(rate, closeTo(0.1, 1e-6));
    // All on one day, no time for a rate: none, even when the flows
    // cancel out, or a fee keeps them apart.
    expect(xirr([(day, -1000), (day, 1000)]), isNull);
    expect(xirr([(day, -1020), (day, 1000)]), isNull);
    expect(xirr([(day, -10), (day.add(const Duration(hours: 5)), 10)]), isNull);
    // Over less than 30 days, none either: bought yesterday and
    // up 1% read +3,678%.
    final yesterday = day.subtract(const Duration(days: 1));
    expect(xirr([(yesterday, -10000), (day, 10100)]), isNull);
    final under = day.add(shortestYearly - const Duration(days: 1));
    expect(xirr([(day, -10000), (under, 10200)]), isNull);
    expect(xirr([(day, -10000), (day.add(shortestYearly), 10200)]), isNotNull);
  });

  test('a rate not given for want of time is told from one with too little '
      'to work out', () {
    final day = DateTime.utc(2026);
    DateTime on(int days) => day.add(Duration(days: days));
    // Bought and valued the same day, or within 30 days of it.
    expect(tooShortForYearly([(day, -1000), (day, 1000)]), isTrue);
    expect(tooShortForYearly([(day, -1000), (on(29), 1020)]), isTrue);
    // 2% in 30 days has one; half as much again in them is over a
    // hundredfold a year, and half of it lost next to nothing left.
    expect(tooShortForYearly([(day, -1000), (on(30), 1020)]), isFalse);
    expect(tooShortForYearly([(day, -1000), (on(30), 1500)]), isTrue);
    expect(tooShortForYearly([(day, -1000), (on(30), 450)]), isTrue);
    // A year is long enough, whatever became of it.
    expect(tooShortForYearly([(day, -1), (on(365), 200)]), isFalse);
    // Nothing come back, or nothing at all: no matter of time.
    expect(tooShortForYearly([(day, -1000)]), isFalse);
    expect(tooShortForYearly([(day, -1000), (on(5), -10)]), isFalse);
    expect(tooShortForYearly(const []), isFalse);
  });

  test('a book says its rate wants time, of a stock and of everything', () {
    Returns returns(DateTime bought, {Set<String> started = const {}}) =>
        Returns(
          FakeInvestments(
            day: DateTime.utc(2026, 10, 9),
            holdings: const [
              Holding('0056', '高股息', shares: 1, price: 33, cost: 30, change: 0),
            ],
            entries: [
              trade('b', EntryType.buy, bought, 30, code: '0056', shares: 1),
            ],
            started: started,
          ),
          today: DateTime.utc(2026, 10, 9),
        );
    final fresh = returns(DateTime.utc(2026, 10));
    expect((fresh.rate(), fresh.tooShort()), (null, true));
    expect(fresh.tooShort(code: '0056'), isTrue);
    final old = returns(DateTime.utc(2025, 10, 9));
    expect((old.rate() == null, old.tooShort()), (false, false));
    // Its cost is not known, however long it is held.
    final started = returns(DateTime.utc(2026, 10), started: {'0056'});
    expect((started.rate(), started.tooShort()), (null, false));
  });

  group('over a book of one stock', () {
    final book = FakeInvestments(
      holdings: const [
        Holding(
          '0056',
          '高股息',
          shares: 1999,
          price: 40,
          cost: 70000,
          change: 0,
          dividends: 3000,
        ),
      ],
      entries: [
        trade(
          'b1',
          EntryType.buy,
          DateTime.utc(2025, 10, 1),
          70000,
          code: '0056',
          shares: 2000,
        ),
        trade(
          'd1',
          EntryType.dividend,
          DateTime.utc(2026, 1, 15),
          1000,
          code: '0056',
        ),
        trade(
          'd2',
          EntryType.dividend,
          DateTime.utc(2026, 7, 15),
          2000,
          code: '0056',
        ),
        // A reduction pays back, but is no dividend to expect again.
        trade(
          'r',
          EntryType.dividend,
          DateTime.utc(2026, 8, 1),
          500,
          code: '0056',
          shares: -1,
        ),
        // Planned for later: not counted today.
        trade(
          'later',
          EntryType.buy,
          DateTime.utc(2026, 12, 1),
          10000,
          code: '0056',
          shares: 100,
        ),
      ],
    );

    test('the rate of the stock is the rate of everything', () {
      final returns = Returns(book, today: book.today);
      final rate = returns.rate(code: '0056');
      expect(rate, isNotNull);
      expect(returns.rate(), closeTo(rate!, 1e-9));
      // Kept: asked again, the same answer.
      expect(identical(returns.rate(code: '0056'), rate), isTrue);
      expect(returns.today, book.today);
      expect(returns.book, book);
    });

    test('the dividends of the last year, a year on, by month', () {
      final returns = Returns(book, today: book.today);
      expect(returns.payingMonths('0056'), [1, 7]);
      expect(
        identical(returns.payingMonths('0056'), returns.payingMonths('0056')),
        isTrue,
      );
      final guesses = returns.expectedDividends();
      expect(
        [for (final g in guesses) g.month],
        [DateTime.utc(2027, 1), DateTime.utc(2027, 7)],
      );
      expect(returns.nextDividend('0056')?.month, DateTime.utc(2027));
      expect(returns.nextDividend('2330'), isNull);
    });
  });

  group("this month's dividend, once booked, is not expected", () {
    FakeInvestments paying(List<Entry> dividends) => FakeInvestments(
      day: DateTime.utc(2026, 12, 20),
      holdings: const [
        Holding('0056', '高股息', shares: 1000, price: 30, cost: 1, change: 0),
      ],
      entries: [
        trade(
          'b',
          EntryType.buy,
          DateTime.utc(2025, 1, 2),
          30000,
          code: '0056',
          shares: 1000,
        ),
        ...dividends,
      ],
    );
    final lastDecember = trade(
      'd1',
      EntryType.dividend,
      DateTime.utc(2025, 12, 22),
      1000,
      code: '0056',
    );

    test('booked: the next is a year on, as 預計配息 shows', () {
      final book = paying([
        lastDecember,
        trade(
          'd2',
          EntryType.dividend,
          DateTime.utc(2026, 12, 10),
          1100,
          code: '0056',
        ),
      ]);
      final returns = Returns(book, today: book.today);
      expect(returns.nextDividend('0056')?.month, DateTime.utc(2027, 12));
      expect(returns.nextDividend('0056')?.amount, 1100);
      expect(
        [for (final g in returns.expectedDividends()) g.month],
        [DateTime.utc(2027, 12)],
      );
      final outlook = DividendOutlook.of(
        returns.expectedDividends(),
        book.today,
      );
      expect(outlook.months[outlook.paying.first], DateTime.utc(2027, 12));
    });

    test('not yet booked, this month is 下次 and the first bar of '
        '預計配息', () {
      final book = paying([lastDecember]);
      final returns = Returns(book, today: book.today);
      final outlook = DividendOutlook.of(
        returns.expectedDividends(),
        book.today,
      );
      expect(outlook.months, hasLength(13));
      expect(outlook.months.first, DateTime.utc(2026, 12));
      expect(outlook.months.last, DateTime.utc(2027, 12));
      expect(outlook.total, 1000);
      expect(outlook.months[outlook.paying.first], DateTime.utc(2026, 12));
      expect(
        returns.nextDividend('0056')?.month,
        outlook.months[outlook.paying.first],
      );
    });
  });

  group('a dividend paid again pairs with one guess', () {
    FakeInvestments paying(List<(DateTime, int)> dividends) => FakeInvestments(
      day: DateTime.utc(2026, 12, 8),
      holdings: const [
        Holding('0056', '高股息', shares: 1000, price: 30, cost: 1, change: 0),
      ],
      entries: [
        trade(
          'b',
          EntryType.buy,
          DateTime.utc(2025, 1, 2),
          30000,
          code: '0056',
          shares: 1000,
        ),
        for (final (i, (day, amount)) in dividends.indexed)
          trade('d$i', EntryType.dividend, day, amount, code: '0056'),
      ],
    );
    List<(DateTime, int)> guesses(FakeInvestments book) => [
      for (final g in Returns(book, today: book.today).expectedDividends())
        (g.month, g.amount),
    ];

    test('a pay day moved into the month before still pairs', () {
      final book = paying([
        (DateTime.utc(2025, 12, 15), 1000),
        (DateTime.utc(2026, 11, 28), 1100),
      ]);
      expect(guesses(book), [(DateTime.utc(2027, 11), 1100)]);
      final returns = Returns(book, today: book.today);
      expect(returns.nextDividend('0056')?.month, DateTime.utc(2027, 11));
    });

    test('of two paid in one month, one booked pays off one', () {
      final book = paying([
        (DateTime.utc(2025, 12, 10), 500),
        (DateTime.utc(2025, 12, 26), 600),
        (DateTime.utc(2026, 12, 3), 520),
      ]);
      expect(guesses(book), [
        (DateTime.utc(2026, 12), 600),
        (DateTime.utc(2027, 12), 520),
      ]);
    });

    test('of two within the window, the one closest to a year on', () {
      // The first of November's 370 days on, not October's 339; the
      // second's year has not come, October's being 299 days on.
      final book = paying([
        (DateTime.utc(2025, 11, 20), 500),
        (DateTime.utc(2025, 12, 30), 600),
        (DateTime.utc(2026, 10, 25), 510),
        (DateTime.utc(2026, 11, 25), 520),
      ]);
      expect(guesses(book), [
        (DateTime.utc(2026, 12), 600),
        (DateTime.utc(2027, 10), 510),
        (DateTime.utc(2027, 11), 520),
      ]);
    });

    test('a quarter apart is no repeat', () {
      final book = paying([
        (DateTime.utc(2025, 12, 20), 300),
        (DateTime.utc(2026, 9, 20), 300),
      ]);
      expect(guesses(book), [
        (DateTime.utc(2026, 12), 300),
        (DateTime.utc(2027, 9), 300),
      ]);
    });
  });

  test('a share is paid on what was held on the ex-date, not on '
      'the eve of the pay day', () {
    // 2,000 held on the ex-date, 2025-11-20; 1,000 sold on 12-01; 2,000
    // paid on 12-15: one a share, so about 1,000 on the 1,000 held now.
    final book = FakeInvestments(
      day: DateTime.utc(2026, 11, 2),
      holdings: const [
        Holding('0056', '高股息', shares: 1000, price: 30, cost: 1, change: 0),
      ],
      entries: [
        trade(
          'b',
          EntryType.buy,
          DateTime.utc(2025, 1, 2),
          60000,
          code: '0056',
          shares: 2000,
        ),
        trade(
          's',
          EntryType.sell,
          DateTime.utc(2025, 12, 1),
          30000,
          code: '0056',
          shares: 1000,
        ),
        trade(
          'd',
          EntryType.dividend,
          DateTime.utc(2025, 12, 15),
          2000,
          code: '0056',
        ),
      ],
    );
    final returns = Returns(book, today: book.today);
    expect(returns.nextDividend('0056')?.amount, 1000);
  });

  group('a dividend pairs with the one closest to a year on', () {
    final today = DateTime.utc(2026, 12, 8);
    FakeInvestments paying(List<DateTime> days) => FakeInvestments(
      day: today,
      holdings: const [
        Holding('00929', '月配', shares: 1000, price: 18, cost: 1, change: 0),
      ],
      entries: [
        trade(
          'b',
          EntryType.buy,
          DateTime.utc(2024, 11, 1),
          18000,
          code: '00929',
          shares: 1000,
        ),
        for (final (i, day) in days.indexed)
          trade('d$i', EntryType.dividend, day, 100, code: '00929'),
      ],
    );
    List<DateTime> months(FakeInvestments book) => [
      for (final g in Returns(book, today: today).expectedDividends()) g.month,
    ];
    DateTime month(int k) => DateTime.utc(2026, 12 + k);

    test('a monthly payer keeps every month of the year to come', () {
      final book = paying([
        for (var k = 0; k < 24; k++) DateTime.utc(2024, 12 + k, 18),
      ]);
      expect(months(book), [for (var k = 0; k < 12; k++) month(k)]);
      // This month's, not yet paid, is 下次.
      expect(
        Returns(book, today: today).nextDividend('00929')?.month,
        month(0),
      );
    });

    test('an every-other-month payer keeps its six', () {
      final book = paying([
        for (var k = 0; k < 24; k += 2) DateTime.utc(2024, 12 + k, 18),
      ]);
      expect(months(book), [for (var k = 0; k < 12; k += 2) month(k)]);
    });

    test('a payer twice a month keeps both of each month', () {
      final book = paying([
        for (var k = 0; k < 23; k++) ...[
          DateTime.utc(2025, 1 + k, 5),
          DateTime.utc(2025, 1 + k, 20),
        ],
      ]);
      expect(months(book), [
        month(0),
        for (var k = 1; k < 12; k++) ...[month(k), month(k)],
      ]);
    });
  });

  test('shares bought 25 days before the pay day are paid on', () {
    final book = FakeInvestments(
      day: DateTime.utc(2026, 12, 8),
      holdings: const [
        Holding('0056', '高股息', shares: 1000, price: 30, cost: 1, change: 0),
      ],
      entries: [
        trade(
          'b',
          EntryType.buy,
          DateTime.utc(2026, 6, 10),
          30000,
          code: '0056',
          shares: 1000,
        ),
        trade(
          'd',
          EntryType.dividend,
          DateTime.utc(2026, 7, 5),
          1500,
          code: '0056',
        ),
      ],
    );
    final returns = Returns(book, today: book.today);
    expect(
      [for (final g in returns.expectedDividends()) (g.month, g.amount)],
      [(DateTime.utc(2027, 7), 1500)],
    );
    expect(returns.nextDividend('0056')?.month, DateTime.utc(2027, 7));
  });

  test('a dividend an old book dated after today is not counted', () {
    final book = FakeInvestments(
      holdings: const [
        Holding('0056', '高股息', shares: 1000, price: 30, cost: 1, change: 0),
      ],
      entries: [
        trade(
          'b',
          EntryType.buy,
          DateTime.utc(2025, 1, 2),
          30000,
          code: '0056',
          shares: 1000,
        ),
        trade(
          'later',
          EntryType.dividend,
          DateTime.utc(2027, 3, 10),
          5000,
          code: '0056',
        ),
      ],
    );
    final returns = Returns(book, today: book.today);
    expect(returns.expectedDividends(), isEmpty);
    expect(returns.nextDividend('0056'), isNull);
    expect(returns.payingMonths('0056'), isEmpty);
  });

  test('a stock held from before the book began has no rate', () {
    final book = FakeInvestments(
      holdings: const [
        Holding('2330', '台積電', shares: 1, price: 1, cost: 1, change: 0),
      ],
      entries: [
        trade('b', EntryType.buy, DateTime.utc(2026), 100, shares: 1),
        trade('s', EntryType.sell, DateTime.utc(2026, 2), 200, shares: 1),
      ],
      started: {'2330'},
    );
    final returns = Returns(book, today: book.today);
    expect(returns.rate(code: '2330'), isNull);
    expect(returns.rate(), isNull);
    expect(returns.leavesOutStarting, isTrue);
  });

  test("everything's rate leaves a stock held from before the book began "
      'out, and is that of the rest', () {
    final book = FakeInvestments(
      day: DateTime.utc(2026, 10, 9),
      holdings: const [
        Holding('2330', '台積電', shares: 1, price: 1, cost: 1, change: 0),
        Holding('0056', '高股息', shares: 1000, price: 33, cost: 30000, change: 0),
      ],
      entries: [
        trade('s', EntryType.sell, DateTime.utc(2026, 2), 200, shares: 1),
        trade(
          'b',
          EntryType.buy,
          DateTime.utc(2025, 10, 9),
          30000,
          code: '0056',
          shares: 1000,
        ),
      ],
      started: {'2330'},
    );
    final returns = Returns(book, today: book.today);
    expect(returns.rate(code: '2330'), isNull);
    // 30,000 a year ago, 33,000 now: 10% a year.
    expect(returns.rate(code: '0056'), closeTo(0.1, 1e-3));
    expect(returns.rate(), closeTo(returns.rate(code: '0056')!, 1e-9));
    expect(returns.leavesOutStarting, isTrue);
    final plain = FakeInvestments(
      holdings: book.holdings,
      entries: [book.entries.last],
    );
    expect(Returns(plain, today: book.today).leavesOutStarting, isFalse);
  });

  test("everything's rate is each stock's trades that count, a "
      'stock with none left out', () {
    final book = FakeInvestments(
      day: DateTime.utc(2026, 10, 9),
      holdings: const [
        Holding('0056', '高股息', shares: 1000, price: 33, cost: 30000, change: 0),
      ],
      entries: [
        trade(
          'b',
          EntryType.buy,
          DateTime.utc(2025, 10, 9),
          30000,
          code: '0056',
          shares: 1000,
        ),
        // Held from the start, but with nothing that counts today: not
        // among everything's stocks, so it does not take the rate away.
        trade(
          'later',
          EntryType.buy,
          DateTime.utc(2027, 1, 4),
          100,
          code: '2330',
          shares: 1,
        ),
      ],
      started: {'2330'},
    );
    final returns = Returns(book, today: book.today);
    expect(returns.rate(), closeTo(0.1, 1e-3));
    expect(returns.rate(code: '2330'), isNull);
  });

  test('a sold-out stock is expected to pay nothing', () {
    final book = FakeInvestments(
      holdings: const [
        Holding('2330', '台積電', shares: 0, price: 1, cost: 0, change: 0),
      ],
      // Bought, paid on 1,000 shares within the year, and all sold since.
      entries: [
        trade(
          'b',
          EntryType.buy,
          DateTime.utc(2025, 1, 2),
          500000,
          code: '2330',
          shares: 1000,
        ),
        trade(
          'd',
          EntryType.dividend,
          DateTime.utc(2026, 3),
          5000,
          code: '2330',
        ),
        trade(
          's',
          EntryType.sell,
          DateTime.utc(2026, 5),
          600000,
          code: '2330',
          shares: 1000,
        ),
      ],
    );
    final returns = Returns(book, today: book.today);
    // Not a guess of 0 either, which would be listed among the payers.
    expect(returns.expectedDividends(), isEmpty);
    expect(returns.nextDividend('2330'), isNull);
  });
}
