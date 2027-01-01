import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/fx/dated_figures.dart' show DatedFigures, MarketHistory;
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/book.dart';
import '../../../support/worth_today.dart';

void main() {
  test('a balance is the opening sum and every entry up to the day', () {
    final book = Book(
      entries: [
        entry('a', amount: 300, date: DateTime.utc(2026, 9, 1)),
        entry('b', type: EntryType.income, amount: 500),
        entry('c', type: EntryType.transfer, amount: 200, to: 'cash'),
      ],
    );
    expect(book.balances.balance('bank'), 1000 - 300 + 500 - 200);
    expect(book.balances.balance('cash'), 50 + 200);
    expect(
      book.balances.balance('bank', until: DateTime.utc(2026, 9, 30)),
      700,
    );
  });

  test('the final balance counts every entry dated ahead, also beyond the '
      'year ahead an entry may now be dated on', () {
    final book = Book(
      entries: [
        entry('a', amount: 300),
        entry('b', amount: 200, date: DateTime.utc(2026, 12, 1)),
        // Beyond today + 365 days (maxDaysAhead), as a clock set forward
        // and corrected, or a restore, can leave one.
        entry('c', amount: 50, date: DateTime.utc(2099, 1, 1)),
      ],
    );
    // 1000 - 300 today; 1000 - 300 - 200 - 50 at the end.
    expect(book.balances.balance('bank'), 700);
    expect(book.balances.finalBalance('bank'), 450);
    expect(book.balances.lastDayAhead('bank'), DateTime.utc(2099, 1, 1));
    // Nothing ahead: today; no entries at all: the opening sum, today.
    expect(book.balances.lastDayAhead('cash'), book.today);
    expect(book.balances.finalBalance('cash'), 50);
  });

  test("an account's entries, newest first, both ends of a transfer", () {
    final book = Book(
      entries: [
        entry('a', amount: 300, date: DateTime.utc(2026, 9, 1)),
        entry('c', type: EntryType.transfer, amount: 200, to: 'cash'),
        entry('b', type: EntryType.income, amount: 500, account: 'cash'),
      ],
    );
    expect([for (final e in book.balances.entriesOf('bank')) e.id], ['c', 'a']);
    expect([for (final e in book.balances.entriesOf('cash')) e.id], ['b', 'c']);
    expect(book.balances.entriesOf('gone'), isEmpty);
  });

  test("an account's entries are copied once per change of the entries, "
      'not on every build that asks', () {
    final ledger = demoLedger();
    final before = ledger.balanceService.entriesOf('cash');
    expect(ledger.balanceService.entriesOf('cash'), same(before));
    ledger.entryCommands.add(
      Entry(
        id: 'r93-6',
        date: DateTime.utc(2026, 10, 3),
        type: EntryType.expense,
        amount: 5,
        account: 'cash',
        category: ledger.categories.forEntries(income: false).first.name,
      ),
    );
    final after = ledger.balanceService.entriesOf('cash');
    expect(after, hasLength(before.length + 1));
    expect([for (final e in after) e.id], contains('r93-6'));
  });

  test("an account's flow in a month, in and out apart", () {
    final book = Book(
      entries: [
        entry('old', amount: 999, date: DateTime.utc(2026, 9, 30)),
        entry('a', amount: 300),
        entry('b', type: EntryType.income, amount: 500),
        entry('c', type: EntryType.transfer, amount: 200, to: 'cash'),
      ],
    );
    // October: 500 in; 300 + 200 out. September's 999 is not counted.
    expect(book.balances.flowOf('bank', day), (inflow: 500, outflow: 500));
    // The cash account received the 200 transfer.
    expect(book.balances.flowOf('cash', day), (inflow: 200, outflow: 0));
    expect(book.balances.flowOf('bank', DateTime.utc(2026, 9, 1)), (
      inflow: 0,
      outflow: 999,
    ));
  });

  test('an account the book has none of has a balance of nothing', () {
    expect(Book().balances.balance('gone'), 0);
  });

  test('a balance is worked out again only after its topics change', () {
    final book = Book(entries: [entry('a', amount: 300)]);
    expect(book.balances.balance('bank'), 700);
    book.entries.add(entry('b', amount: 100));
    // Still the answer worked out before: nothing said the entries changed.
    expect(book.balances.balance('bank'), 700);
    book.cache.forget(const {Topic.budgets});
    expect(book.balances.balance('bank'), 700);
    book.cache.forget(const {Topic.entries});
    expect(book.balances.balance('bank'), 600);
  });

  test('a change to one account\'s entries leaves the others\' balances '
      'as they were, and moves its own', () {
    final book = Book(
      entries: [
        entry('a', amount: 300),
        entry('t', type: EntryType.transfer, amount: 200, to: 'cash'),
      ],
    );
    expect(book.balances.balance('bank'), 1000 - 300 - 200);
    expect(book.balances.balance('cash'), 50 + 200);
    book.entries.add(entry('b', amount: 100));
    book.cache.forget(const {Topic.entries});
    expect(book.balances.balance('bank'), 1000 - 300 - 200 - 100);
    expect(book.balances.balance('cash'), 250, reason: 'kept, and still so');
    // The transfer made smaller: both of its ends move.
    book.entries[1] = entry(
      't',
      type: EntryType.transfer,
      amount: 50,
      to: 'cash',
    );
    book.cache.forget(const {Topic.entries});
    expect(book.balances.balance('cash'), 50 + 50);
    expect(book.balances.balance('bank'), 1000 - 300 - 50 - 100);
  });

  test('a foreign account without a rate is left out of the worth', () {
    final book = Book(
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 1000),
        Account('usd', '美元', AccountKind.bank, 10000, currency: 'USD'),
      ],
    );
    expect(book.balances.unrated.map((a) => a.id), ['usd']);
    expect(book.balances.heldOn(book.today), 1000);
  });

  test('an archived foreign account holding nothing is not '
      'named for want of a rate; one still holding money is', () {
    final book = Book(
      accounts: const [
        Account(
          'gone',
          '舊美元',
          AccountKind.bank,
          0,
          currency: 'USD',
          archived: true,
        ),
        Account(
          'kept',
          '舊日圓',
          AccountKind.bank,
          500,
          currency: 'JPY',
          archived: true,
        ),
      ],
    );
    expect(book.balances.unrated.map((a) => a.id), ['kept']);
  });

  test('an account is worth today what the net worth counts it '
      'at, a rate only the dated table keeps included', () {
    // GBP is on no board today; a board of 40 days ago kept it at 40.
    final book = Book(
      accounts: const [
        Account('gbp', '英鎊', AccountKind.bank, 10000, currency: 'GBP'),
      ],
      history: MarketHistory(
        buying: DatedFigures({
          'GBP': {BusinessDate(2026, 8, 25): 40.0},
        }),
      ),
    );
    final gbp = book.accounts.byId('gbp')!;
    // £100.00 x 40 = 4,000, in the total and in the account's own worth;
    // not named as left out of the total.
    expect(book.balances.netWorth(book.today).saved, 4000);
    expect(book.balances.worthOf(gbp), 4000);
    expect(book.balances.ratedWorthOf(gbp), 4000);
    expect(book.balances.unrated, isEmpty);
  });

  test('a foreign account counts at its rate once there is one', () {
    final book = Book(
      accounts: const [
        Account('usd', '美元', AccountKind.bank, 10000, currency: 'USD'),
      ],
      rates: {'USD': 32},
    );
    expect(book.balances.unrated, isEmpty);
    // 10000 cents is 100 dollars.
    expect(book.balances.heldOn(book.today), 3200);
  });

  test('what is owed on cards and loans is told apart from assets', () {
    final book = Book(
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 1000),
        Account('card', '卡', AccountKind.card, -300),
        Account('loan', '房貸', AccountKind.loan, -5000),
      ],
    );
    expect(book.balances.heldOn(book.today), 1000);
    expect(
      book.balances.owedOnKind(book.today, AccountKind.card, book.accounts),
      300,
    );
    expect(
      book.balances.owedOnKind(book.today, AccountKind.loan, book.accounts),
      5000,
    );
    expect(book.balances.netWorthAt(day), 1000 - 300 - 5000);
  });

  test('a card paid more than it owed is money held: net worth counts it, '
      'and both ways of reading net worth agree', () {
    final book = Book(
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 1000),
        // NT$200 overpaid: the bank owes it back on the next bill.
        Account('card', '卡', AccountKind.card, 200),
        Account('loan', '房貸', AccountKind.loan, -500),
      ],
    );
    final worth = book.balances.netWorth(book.today);
    expect(worth.heldBy, {'bank': 1000, 'card': 200});
    expect(worth.owedBy, {'loan': 500});
    expect(
      book.balances.owedOnKind(book.today, AccountKind.card, book.accounts),
      0,
    );
    // 1,000 + 200 - 500, whichever way it is read.
    expect(book.balances.netWorthAt(book.today), 700);
    expect(book.balances.heldOn(book.today), 1200);
  });

  group('an account\'s balance over time', () {
    test('level between changes, both ends given, what lies ahead left '
        'out', () {
      final book = Book(
        accounts: const [Account('bank', '銀行', AccountKind.bank, 1000)],
        entries: [
          entry('old', amount: 100, date: DateTime.utc(2026, 8, 1)),
          entry('a', amount: 50, date: DateTime.utc(2026, 9, 20)),
          entry('b', amount: 20, date: DateTime.utc(2026, 9, 20)),
          entry('c', amount: 10, date: DateTime.utc(2026, 9, 21)),
          entry('ahead', amount: 999, date: DateTime.utc(2026, 10, 6)),
        ],
      );
      expect(book.balances.trend('bank', from: DateTime.utc(2026, 9, 4)), [
        // 1,000 opened, 100 spent in August.
        (day: DateTime.utc(2026, 9, 4), value: 900),
        // Level until the day before both of 9/20's: 900 - 50 - 20.
        (day: DateTime.utc(2026, 9, 19), value: 900),
        (day: DateTime.utc(2026, 9, 20), value: 830),
        (day: DateTime.utc(2026, 9, 21), value: 820),
        (day: DateTime.utc(2026, 10, 4), value: 820),
      ]);
      expect(book.balances.firstChange('bank'), DateTime.utc(2026, 8, 1));
    });

    test('a change on the first day is in its first value, one today in '
        'its last', () {
      final book = Book(
        accounts: const [Account('bank', '銀行', AccountKind.bank, 1000)],
        entries: [
          entry('a', amount: 100, date: DateTime.utc(2026, 9, 30)),
          entry('b', amount: 30, date: DateTime.utc(2026, 10, 4)),
        ],
      );
      expect(book.balances.trend('bank', from: DateTime.utc(2026, 9, 30)), [
        (day: DateTime.utc(2026, 9, 30), value: 900),
        (day: DateTime.utc(2026, 10, 3), value: 900),
        (day: DateTime.utc(2026, 10, 4), value: 870),
      ]);
    });

    test('nothing yet: one level line, and no first change, one dated '
        'ahead not counted', () {
      final book = Book(
        accounts: const [Account('bank', '銀行', AccountKind.bank, 1000)],
        entries: [entry('p', amount: 5, date: DateTime.utc(2026, 10, 6))],
      );
      expect(book.balances.trend('bank', from: DateTime.utc(2026, 9, 4)), [
        (day: DateTime.utc(2026, 9, 4), value: 1000),
        (day: DateTime.utc(2026, 10, 4), value: 1000),
      ]);
      expect(book.balances.firstChange('bank'), isNull);
    });
  });

  group('one net worth', () {
    test('a card paid past what it owed is held, not dropped', () {
      final book = Book(
        accounts: const [
          Account('bank', '銀行', AccountKind.bank, 1000),
          Account('card', '卡', AccountKind.card, 5000),
        ],
      );
      final worth = book.balances.netWorth(day);
      // Held: bank 1000 + the card's credit 5000 = 6000; nothing owed.
      expect(worth.saved, 6000);
      expect(worth.owed, 0);
      expect(worth.net, 6000);
      expect(book.balances.netWorthAt(day), 6000);
      expect(book.balances.heldOn(book.today), 6000);
      expect(
        book.balances.owedOnKind(book.today, AccountKind.card, book.accounts),
        0,
      );
    });

    test('one card in credit and one in debt each stand on their side', () {
      final book = Book(
        accounts: const [
          Account('bank', '銀行', AccountKind.bank, 1000),
          Account('c1', '卡甲', AccountKind.card, 5000),
          Account('c2', '卡乙', AccountKind.card, -3000),
        ],
      );
      final worth = book.balances.netWorth(day);
      // Held 1000 + 5000 = 6000, owed 3000: 3000.
      expect((worth.held, worth.owed, worth.net), (6000, 3000, 3000));
      expect(
        book.balances.owedOnKind(book.today, AccountKind.card, book.accounts),
        3000,
      );
    });

    test('nothing happened this month: the change since last month is 0', () {
      final book = Book(
        accounts: const [
          Account('bank', '銀行', AccountKind.bank, 1000),
          Account('card', '卡', AccountKind.card, 5000),
        ],
      );
      final moved =
          book.balances.netWorth(day).net -
          book.balances.netWorthAt(DateTime.utc(2026, 9, 30));
      expect(moved, 0);
    });

    test('the parts: in accounts, in shares, lent, owed', () {
      final book = Book(
        accounts: const [
          Account('bank', '銀行', AccountKind.bank, 1000),
          Account('ming', '小明', AccountKind.receivable, 300),
          Account('amy', '小美', AccountKind.receivable, -200),
          Account('loan', '房貸', AccountKind.loan, -5000),
        ],
      );
      final worth = book.balances.netWorth(day);
      // Saved 1000, lent 300; owed: what is owed to 小美 200 + the loan
      // 5000 = 5200; net 1300 - 5200 = -3900.
      expect(worth.saved, 1000);
      expect(worth.invested, 0);
      expect(worth.lent, 300);
      expect(worth.owed, 5200);
      expect(worth.net, -3900);
    });
  });

  group('foreign balances by side', () {
    test('a US\$ card debt is valued at the selling rate, a deposit at '
        'the buying rate', () {
      final book = Book(
        accounts: const [
          Account('usd', '美元', AccountKind.bank, 10000, currency: 'USD'),
          Account(
            'uc',
            '美元卡',
            AccountKind.card,
            -10000,
            currency: 'USD',
            closingDay: 5,
            dueDay: 20,
          ),
        ],
        rates: {'USD': 32},
        sellRates: {'USD': 32.5},
      );
      // US$100 held x 32 = 3200; US$100 owed x 32.5 = 3250.
      expect(book.balances.worthOf(book.accounts.resolve('usd')), 3200);
      expect(book.balances.worthOf(book.accounts.resolve('uc')), -3250);
      // So is a part of it, as its statement asks; paid beyond, it is held.
      expect(book.balances.owedAtHome(book.accounts.resolve('uc'), 1000), 325);
      expect(
        book.balances.owedAtHome(book.accounts.resolve('uc'), -1000),
        -320,
      );
      expect(
        book.balances.owedOnKind(book.today, AccountKind.card, book.accounts),
        3250,
      );
      // 3200 - 3250 = -50: the spread is owed too.
      expect(book.balances.netWorthAt(day), -50);
    });
  });

  group('a refund of a purchase in instalments', () {
    const card = Account(
      'card',
      '信用卡',
      AccountKind.card,
      0,
      closingDay: 5,
      dueDay: 20,
    );
    Book make({int? refund = 1200}) => Book(
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0), card],
      entries: [
        entry(
          'p',
          date: DateTime.utc(2026, 8, 10),
          amount: 1200,
          account: 'card',
          installments: 12,
        ),
        if (refund != null)
          entry(
            'r',
            type: EntryType.income,
            date: DateTime.utc(2026, 9, 20),
            amount: refund,
            account: 'card',
            refundOf: 'p',
          ),
      ],
    );

    test('refunded in full, the card owes nothing at once', () {
      final book = make();
      // 100 billed on 9/5; on 9/20 the 1100 not billed is billed at once
      // and the 1200 given back: -100 - 1100 + 1200 = 0.
      expect(
        book.balances.balance('card', until: DateTime.utc(2026, 9, 19)),
        -100,
      );
      expect(book.balances.balance('card'), 0);
      expect(
        book.balances.balance('card', until: DateTime.utc(2027, 12, 31)),
        0,
      );
      expect(book.balances.netWorthAt(day), 0);
      expect(book.balances.stillToBill(book.entries.byId('p')!), 0);
      expect(book.statements.instalmentsOn(card), isEmpty);
      // What the refund did to the card: +100 net.
      expect(book.balances.effect(book.entries.byId('r')!, 'card'), 100);
    });

    test('half refunded, the instalments left shrink by half', () {
      final book = make(refund: 600);
      // 1100 not billed by 9/20: 600 billed at once, the 500 left shared
      // over the 11 instalments of 100 -> 46 or 45 each.
      expect(book.balances.balance('card'), -100);
      expect(book.balances.stillToBill(book.entries.byId('p')!), 500);
      expect(
        book.balances.balance('card', until: DateTime.utc(2027, 12, 31)),
        -600,
      );
    });

    test('the statement and what was spent since agree with the balance', () {
      final book = make();
      final c = book.accounts.resolve('card');
      // Closed 9/5 owing 100; since then the refund, +100 net.
      expect(book.statements.statementDue(c), 100);
      final since = book.statements
          .unbilled(c)
          .fold(0, (sum, e) => sum - book.balances.effect(e, 'card'));
      expect(since, -100);
      expect(-book.balances.balance('card'), 100 + since);
    });
  });

  group('flows follow the days the balance moves', () {
    const card = Account(
      'card',
      '信用卡',
      AccountKind.card,
      0,
      closingDay: 5,
      dueDay: 20,
    );
    Book make() => Book(
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0), card],
      entries: [
        entry(
          'p',
          date: DateTime.utc(2026, 8, 10),
          amount: 1200,
          account: 'card',
          installments: 12,
        ),
      ],
    );

    test('a month\'s flow is what its statements billed', () {
      final b = make().balances;
      // Bought 8/10, the first instalment billed 9/5.
      expect(b.flowOf('card', DateTime.utc(2026, 8, 1)), (
        inflow: 0,
        outflow: 0,
      ));
      expect(b.flowOf('card', DateTime.utc(2026, 9, 1)), (
        inflow: 0,
        outflow: 100,
      ));
    });

    test('the line steps down on the day a statement closes, not on the '
        'day it was bought', () {
      final b = make().balances;
      // Bought 8/10; of the statements only 9/5 has closed by 10/4: -100.
      final before = b.balance('card', until: DateTime.utc(2026, 8, 9));
      expect(b.trend('card', from: DateTime.utc(2026, 8, 9)), [
        (day: DateTime.utc(2026, 8, 9), value: before),
        (day: DateTime.utc(2026, 9, 4), value: before),
        (day: DateTime.utc(2026, 9, 5), value: before - 100),
        (day: DateTime.utc(2026, 10, 4), value: before - 100),
      ]);
      expect(b.balance('card'), before - 100);
    });
  });

  group('edges', () {
    test('a transfer takes its fee from where it left and brings what '
        'arrived where it went', () {
      final book = Book(
        accounts: const [
          Account('bank', '銀行', AccountKind.bank, 10000),
          Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
        ],
        entries: [
          Entry(
            id: 't',
            date: day,
            type: EntryType.transfer,
            amount: 3200,
            fee: 15,
            account: 'bank',
            to: 'usd',
            received: 10000,
          ),
        ],
      );
      // 10,000 - 3,200 - 15; US\$100.00 arrived.
      expect(book.balances.balance('bank'), 6785);
      expect(book.balances.balance('usd'), 10000);
    });

    test('an account left out of the net worth counts in none of it', () {
      final book = Book(
        accounts: const [
          Account('bank', '銀行', AccountKind.bank, 1000),
          Account('side', '私房', AccountKind.bank, 500, inNetWorth: false),
          Account('card', '卡', AccountKind.card, -300),
          Account('old', '舊卡', AccountKind.card, -700, inNetWorth: false),
        ],
      );
      final worth = book.balances.netWorth(day);
      expect((worth.saved, worth.owed), (1000, 300));
      expect(
        book.balances.owedOnKind(book.today, AccountKind.card, book.accounts),
        300,
      );
    });

    test('the worth of a day gone by counts what was then', () {
      final book = Book(
        entries: [entry('a', amount: 300, date: DateTime.utc(2026, 9, 15))],
      );
      // bank 1000 and cash 50 on 9/1; 300 less once spent.
      expect(book.balances.netWorth(DateTime.utc(2026, 9, 1)).saved, 1050);
      expect(book.balances.netWorth(day).saved, 750);
    });

    test('a new day is asked again: the flow and the line take in a 預定 '
        'entry once its day comes', () {
      final book = Book(
        entries: [entry('p', amount: 500, date: DateTime.utc(2026, 10, 6))],
      );
      expect(book.balances.flowOf('bank', day).outflow, 0);
      final from = DateTime.utc(2026, 10, 1);
      final before = book.balances.balance('bank');
      expect(book.balances.trend('bank', from: from).last.value, before);
      book.today = DateTime.utc(2026, 10, 6);
      expect(book.balances.flowOf('bank', day).outflow, 500);
      expect(book.balances.trend('bank', from: from).last, (
        day: DateTime.utc(2026, 10, 6),
        value: before - 500,
      ));
    });

    test('a card given new billing days bills its instalments again by '
        'them', () {
      Account card(int closingDay) => Account(
        'card',
        '卡',
        AccountKind.card,
        0,
        closingDay: closingDay,
        dueDay: 20,
      );
      final book = Book(
        accounts: [card(25)],
        entries: [
          entry(
            'plan',
            account: 'card',
            amount: 3000,
            installments: 3,
            date: DateTime.utc(2026, 9, 1),
          ),
        ],
      );
      // Closing on the 25th: one share billed by 10/4 (on 9/25).
      expect(book.balances.balance('card'), -1000);
      book.accounts.replaceWith([card(2)]);
      book.cache.forget(const {Topic.accounts});
      // Closing on the 2nd: billed on 9/2 and 10/2.
      expect(book.balances.balance('card'), -2000);
    });
  });

  test('the shares of a day gone by are those then held (mutation review '
      '11)', () {
    final ledger = Ledger(
      today: day,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
      categories: [],
      entries: [
        Entry(
          id: 'b',
          date: DateTime.utc(2026, 10, 2),
          type: EntryType.buy,
          amount: 1000,
          account: 'bank',
          category: investmentCategory,
          holding: '2330',
          shares: 10,
        ),
      ],
      holdings: const [
        Holding('2330', '台積電', shares: 0, price: 100, cost: 0, change: 0),
      ],
      budgets: const [],
      recurring: const [],
    );
    // None held on 10/1; 10 x 100 today.
    expect(
      ledger.balanceService.netWorth(DateTime.utc(2026, 10, 1)).invested,
      0,
    );
    expect(ledger.balanceService.netWorth(day).invested, 1000);
  });

  test('what each account holds or owes is the one side rule '
      'of the net worth', () {
    final book = Book(
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 10000),
        Account(
          'card',
          '卡',
          AccountKind.card,
          3000,
          closingDay: 10,
          dueDay: 25,
        ),
        Account('loan', '貸', AccountKind.loan, 2000, dueDay: 5),
        Account('old', '舊', AccountKind.bank, 4000, archived: true),
        Account('card2', '卡二', AccountKind.card, -700, closingDay: 1),
        Account('ann', '阿安', AccountKind.receivable, 0),
      ],
    );
    final w = book.balances.netWorth(book.today);
    // 10,000 + 3,000 + 2,000 + 4,000 held; 700 owed on 卡二.
    expect(w.heldBy, {'bank': 10000, 'card': 3000, 'loan': 2000, 'old': 4000});
    expect(w.owedBy, {'card2': 700});
    expect(w.heldBy.values.fold(0, (a, b) => a + b), w.saved + w.lent);
    expect(
      book.balances.owedOnKind(book.today, AccountKind.card, book.accounts),
      700,
    );
    expect(
      book.balances.owedOnKind(book.today, AccountKind.loan, book.accounts),
      0,
    );
  });

  test('a stock whose only close is a later day has no price on a day '
      'before it', () {
    final close = DateTime.utc(2026, 12, 24);
    final ledger = Ledger(
      today: DateTime.utc(2026, 12, 25),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: starterCategories(),
      entries: const [],
      holdings: const [
        Holding(
          '0050',
          '台灣50',
          shares: 3000,
          price: 89.25,
          cost: 154000,
          change: 0,
        ),
      ],
      budgets: const [],
      recurring: const [],
      quotedOn: close,
      quoteDays: {'0050': close},
      history: MarketHistory(
        closes: DatedFigures({
          '0050': {BusinessDate(2026, 12, 24): 89.25},
        }),
      ),
    );
    final service = ledger.balanceService;
    expect(service.unpricedOn(DateTime.utc(2026, 11, 25)), 1);
    expect(service.unpricedOn(close), 0);
  });
}
