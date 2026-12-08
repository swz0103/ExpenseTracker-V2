import 'package:core/foundation_values.dart'
    show BusinessDate, Verified, WeekendsOnly;
import 'package:domain/credit_cards.dart' show BillDue, CardScheduleChange;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/app/ledger_cards.dart';
import 'package:ledger_cards/calc/card_summary.dart';
import 'package:flutter_test/flutter_test.dart';

/// The day the card is looked at: the statement closing on 9/20 is the
/// last one closed, due on 10/5.
final _today = DateTime.utc(2026, 10, 4);

Entry _spend(
  String id,
  int day,
  int amount, {
  int month = 9,
  List<String> tags = const [],
  EntryType type = EntryType.expense,
  int installments = 1,
  EntryMark? mark,
}) => Entry(
  id: id,
  date: DateTime.utc(2026, month, day),
  type: type,
  amount: amount,
  account: 'card',
  category: '購物休閒',
  tags: tags,
  installments: installments,
  mark: mark,
);

CardSummary _summary({
  List<Entry> entries = const [],
  int? limit = 50000,
  Map<DateTime, DateTime> closes = const {},
  int closingDay = 20,
  DateTime? today,
}) {
  final card = Account(
    'card',
    '日常卡',
    AccountKind.card,
    0,
    closingDay: closingDay,
    dueDay: 5,
    limit: limit,
    closes: closes,
  );
  final ledger = Ledger(
    today: today ?? _today,
    accounts: [const Account('bank', '銀行', AccountKind.bank, 100000), card],
    categories: const [],
    entries: entries,
    holdings: const [],
    budgets: const [],
    recurring: const [],
  );
  return CardSummary.of(
    ledger.account('card'),
    book: LedgerCards(ledger),
    today: ledger.today,
  );
}

void main() {
  test('the last statement closed, what it owes and when it is due', () {
    final card = _summary(
      entries: [_spend('a', 10, 1200), _spend('b', 25, 300)],
    );
    expect(
      (card.start, card.end, card.due),
      (
        DateTime.utc(2026, 8, 21),
        DateTime.utc(2026, 9, 20),
        DateTime.utc(2026, 10, 5),
      ),
    );
    expect(card.owed, 1200);
    // Due 10/5, looked at 10/4: one day left.
    expect(card.billStatus, BillDue(BusinessDate(2026, 10, 5), 1));
    expect(card.unbilled.map((e) => e.id), ['b']);
    expect(card.spentSince, 300);
    expect((card.daysGone, card.cycleDays), (14, 30));
  });

  test('繳卡款 starts a transfer of what is owed, from the main account', () {
    final payment = _summary(entries: [_spend('a', 10, 1200)]).payment!;
    expect(
      (payment.type, payment.amount, payment.account, payment.to),
      (EntryType.transfer, 1200, 'bank', 'card'),
    );
    expect(payment.note, '日常卡繳款');
    expect(_summary().payment, isNull);
  });

  test('the credit left counts instalments still to be billed', () {
    final card = _summary(
      entries: [
        _spend('a', 10, 10000),
        _spend('tv', 1, 12000, month: 9, installments: 6),
      ],
    );
    // One of six billed on 9/20: 10,000 left of the 12,000.
    expect(card.plans.map((e) => e.id), ['tv']);
    expect(card.periodsBilled(card.plans.single), 1);
    expect(card.unbilledOf(card.plans.single), 10000);
    expect(card.pending, 10000);
    expect(card.debt, 12000);
    expect(card.available, 50000 - 12000 - 10000);
    expect(card.usedPercent, 44);
    expect(card.nearLimit, isFalse);
  });

  test('the next period shows what it bills, the remainder in the first', () {
    // 10,001 in three: 3,335 first, then 3,333 each. Bought 10/1, after
    // the 9/20 close: none billed, the 10/20 close bills 3,335.
    final first = _summary(
      entries: [_spend('tv', 1, 10001, month: 10, installments: 3)],
    );
    expect(first.periodsBilled(first.plans.single), 0);
    expect(first.nextBilled(first.plans.single), 3335);
    // Bought 9/1: billed 3,335 on 9/20, the 10/20 close bills 3,333.
    final second = _summary(entries: [_spend('tv', 1, 10001, installments: 3)]);
    expect(second.periodsBilled(second.plans.single), 1);
    expect(second.nextBilled(second.plans.single), 3333);
  });

  group('after a partial refund, and on a closing day (review 48 #3)', () {
    // 12,000 in six from 9/10 on a card closing on the 20th: 2,000 billed
    // on each of 9/20, 10/20, 11/20, 12/20, 1/20, 2/20.
    final plan = _spend('p', 10, 12000, installments: 6);

    test('the next period is what the book will bill, refunds off', () {
      // On 11/25 three are billed; 3,000 refunded on 11/22 cancels 3,000
      // of the 6,000 left: 1,000 at each of the three closes to come.
      final card = _summary(
        entries: [
          plan,
          Entry(
            id: 'r',
            date: DateTime.utc(2026, 11, 22),
            type: EntryType.income,
            amount: 3000,
            account: 'card',
            category: '購物休閒',
            refundOf: 'p',
          ),
        ],
        today: DateTime.utc(2026, 11, 25),
      );
      final e = card.plans.single;
      expect(card.periodsBilled(e), 3);
      expect(card.unbilledOf(e), 3000);
      expect(card.nextBilled(e), 1000);
      // The periods to come add up to what is left: 3 × 1,000.
      expect(card.nextBilled(e) * (6 - card.periodsBilled(e)), 3000);
    });

    test('第 n 期 and 剩 are read at the same moment', () {
      for (final (day, periods, left) in [
        // 11/19: two billed (9/20, 10/20), 8,000 left.
        (19, 2, 8000),
        // 11/20, the close: billed today, so three and 6,000 (it said
        // 第 2 期 · 剩 6,000).
        (20, 3, 6000),
        (21, 3, 6000),
      ]) {
        final card = _summary(
          entries: [plan],
          today: DateTime.utc(2026, 11, day),
        );
        final e = card.plans.single;
        expect(
          (card.periodsBilled(e), card.unbilledOf(e)),
          (periods, left),
          reason: '11/$day',
        );
      }
    });
  });

  test('without a limit nothing about it is shown', () {
    final card = _summary(limit: null);
    expect(
      (card.available, card.usedShare, card.usedPercent),
      (null, null, null),
    );
    expect(card.nearLimit, isFalse);
  });

  test('80% of the limit taken is near it', () {
    final card = _summary(entries: [_spend('a', 10, 40000)]);
    expect(card.usedPercent, 80);
    expect(card.nearLimit, isTrue);
  });

  group('R26: a cycle that starts on a close held to the month end', () {
    // Looked at 3 days after each close [end]; the cycle runs to the
    // next close, which falls on the closing day itself again.
    for (final (closingDay, end, next, days) in [
      // Closing 31: Feb 28 -> Mar 31 is 31 days (28 Feb + 31 = 31 Mar).
      (31, DateTime.utc(2026, 2, 28), DateTime.utc(2026, 3, 31), 31),
      // Leap year: Feb 29 -> Mar 31, 31 days.
      (31, DateTime.utc(2028, 2, 29), DateTime.utc(2028, 3, 31), 31),
      // Apr 30 -> May 31, Jun 30 -> Jul 31, Sep 30 -> Oct 31,
      // Nov 30 -> Dec 31: 31 days each.
      (31, DateTime.utc(2026, 4, 30), DateTime.utc(2026, 5, 31), 31),
      (31, DateTime.utc(2026, 6, 30), DateTime.utc(2026, 7, 31), 31),
      (31, DateTime.utc(2026, 9, 30), DateTime.utc(2026, 10, 31), 31),
      (31, DateTime.utc(2026, 11, 30), DateTime.utc(2026, 12, 31), 31),
      // Closing 30: Feb 28 -> Mar 30 is 30 days; Feb 29 -> Mar 30, 30.
      (30, DateTime.utc(2026, 2, 28), DateTime.utc(2026, 3, 30), 30),
      (30, DateTime.utc(2028, 2, 29), DateTime.utc(2028, 3, 30), 30),
      // Closing 29: Feb 28 -> Mar 29 is 29 days.
      (29, DateTime.utc(2026, 2, 28), DateTime.utc(2026, 3, 29), 29),
    ]) {
      test('closing day $closingDay, closed $end', () {
        final card = _summary(
          closingDay: closingDay,
          today: end.add(const Duration(days: 3)),
        );
        expect(card.end, end);
        expect(card.nextClose, next);
        expect((card.daysGone, card.cycleDays), (3, days));
      });
    }
  });

  test('R28: two closes moved apart make a 42-day cycle, not a 0-day one', () {
    // Closing 15: the February close moved 7 days earlier (8 Feb), the
    // March one 7 days later (22 Mar); 8 Feb -> 22 Mar is 28 + 14 = 42
    // days, 21 of them gone on 1 Mar.
    final card = _summary(
      closingDay: 15,
      closes: {
        DateTime.utc(2027, 2, 15): DateTime.utc(2027, 2, 8),
        DateTime.utc(2027, 3, 15): DateTime.utc(2027, 3, 22),
      },
      today: DateTime.utc(2027, 3, 1),
    );
    expect(card.end, DateTime.utc(2027, 2, 8));
    expect(card.nextClose, DateTime.utc(2027, 3, 22));
    expect(card.scheduledClose, DateTime.utc(2027, 3, 15));
    expect((card.daysGone, card.cycleDays), (21, 42));
  });

  test('a moved close is told with the day it was due', () {
    final moved = _summary(
      closes: {DateTime.utc(2026, 10, 20): DateTime.utc(2026, 10, 17)},
    );
    expect(moved.nextClose, DateTime.utc(2026, 10, 17));
    expect(moved.scheduledClose, DateTime.utc(2026, 10, 20));
    final plain = _summary();
    expect(plain.scheduledClose, plain.nextClose);
  });

  test('cashback and fees are summed by their mark, this year and this '
      'cycle', () {
    final card = _summary(
      entries: [
        _spend(
          'r1',
          5,
          100,
          month: 3,
          tags: ['回饋'],
          type: EntryType.income,
          mark: EntryMark.reward,
        ),
        _spend(
          'r2',
          25,
          40,
          tags: ['回饋'],
          type: EntryType.income,
          mark: EntryMark.reward,
        ),
        _spend(
          'fee',
          1,
          1800,
          month: 2,
          tags: ['年費'],
          mark: EntryMark.annualFee,
        ),
      ],
    );
    expect(card.markedThisYear(EntryMark.reward), 140);
    expect(card.markedSinceClose(EntryMark.reward), 40);
    expect(card.markedThisYear(EntryMark.annualFee), 1800);
  });

  test('a tag renamed changes no figure; a tag alone makes none (D52)', () {
    final card = _summary(
      entries: [
        _spend(
          'r1',
          25,
          40,
          tags: ['獎勵'],
          type: EntryType.income,
          mark: EntryMark.reward,
        ),
        _spend('r2', 26, 70, tags: ['回饋'], type: EntryType.income),
      ],
    );
    expect(card.markedThisYear(EntryMark.reward), 40);
    expect(card.markedSinceClose(EntryMark.reward), 40);
  });

  test('an annual fee given back is taken off the year\'s (r13 F7)', () {
    final fee = _spend(
      'fee',
      1,
      1800,
      month: 2,
      tags: ['年費'],
      mark: EntryMark.annualFee,
    );
    final waived = Entry(
      id: 'waived',
      date: DateTime.utc(2026, 3, 5),
      type: EntryType.income,
      amount: 1800,
      account: 'card',
      category: '購物休閒',
      refundOf: 'fee',
    );
    final card = _summary(entries: [fee, waived]);
    // 1800 charged, 1800 given back: 0.
    expect(card.markedThisYear(EntryMark.annualFee), 0);
    expect(card.markedThisYear(EntryMark.reward), 0);
  });

  test('the cashback and fee the page starts carry their mark', () {
    final card = _summary();
    expect(card.extra(EntryType.income).mark, EntryMark.reward);
    expect(card.extra(EntryType.expense).mark, EntryMark.annualFee);
  });

  test('a 預定 cashback, fee or purchase counts on its day only (D71)', () {
    // Looked at 10/4. 回饋 of 40 on 9/25 counts; 60 on 10/9 is 預定.
    // 年費 of 1,800 on 2/1 counts; 900 on 10/20 is 預定. A purchase of
    // 500 on 10/12 is 預定 too.
    final card = _summary(
      entries: [
        _spend(
          'r2',
          25,
          40,
          tags: ['回饋'],
          type: EntryType.income,
          mark: EntryMark.reward,
        ),
        _spend(
          'r3',
          9,
          60,
          month: 10,
          tags: ['回饋'],
          type: EntryType.income,
          mark: EntryMark.reward,
        ),
        _spend(
          'fee',
          1,
          1800,
          month: 2,
          tags: ['年費'],
          mark: EntryMark.annualFee,
        ),
        _spend(
          'fee2',
          20,
          900,
          month: 10,
          tags: ['年費'],
          mark: EntryMark.annualFee,
        ),
        _spend('later', 12, 500, month: 10),
      ],
    );
    expect(card.markedThisYear(EntryMark.reward), 40);
    expect(card.markedSinceClose(EntryMark.reward), 40);
    expect(card.markedThisYear(EntryMark.annualFee), 1800);
    expect(card.markedSinceClose(EntryMark.annualFee), 0);
    // Since the 9/20 close only the 9/25 cashback counts: −40 spent.
    expect(card.unbilled.map((e) => e.id), ['r2']);
    expect(card.spentSince, -40);
  });

  test('a cashback or fee starts on the card, tagged and named', () {
    final card = _summary();
    final reward = card.extra(EntryType.income);
    expect((reward.account, reward.note), ('card', '日常卡回饋'));
    expect(reward.tags, ['回饋']);
    final fee = card.extra(EntryType.expense);
    expect(fee.category, feeCategory);
    expect(fee.tags, ['年費']);
    expect(card.spending.account, 'card');
    expect((card.closingDay, card.dueDay), (20, 5));
  });

  test('a due day on a day off is paid by the next business day', () {
    // 2026-10-05 is a Monday: it stays.
    expect(payByOf(DateTime.utc(2026, 10, 5)).value, BusinessDate(2026, 10, 5));
    // Fri 2026-10-09 is a make-up holiday, then the weekend: Mon 10-12.
    final holiday = payByOf(DateTime.utc(2026, 10, 9));
    expect(holiday, isA<Verified<BusinessDate>>());
    expect(holiday.value, BusinessDate(2026, 10, 12));
    // Sat 2028-01-01: 2028 is not in the table, weekends only: Mon 01-03.
    final unknown = payByOf(DateTime.utc(2028, 1, 1));
    expect(unknown, isA<WeekendsOnly<BusinessDate>>());
    expect(unknown.value, BusinessDate(2028, 1, 3));
  });

  group('credit taken from day to day (D67)', () {
    test('2,396 in 6 bought on the closing day: debt + still to bill is '
        '2,396 on every day, closing days included', () {
      var now = DateTime.utc(2026, 9, 5);
      final ledger = Ledger(
        today: now,
        clock: () => now,
        accounts: const [
          Account(
            'card',
            '卡',
            AccountKind.card,
            0,
            closingDay: 5,
            dueDay: 20,
            limit: 10000,
          ),
        ],
        categories: const [],
        entries: [
          Entry(
            id: 'a',
            date: DateTime.utc(2026, 9, 5),
            type: EntryType.expense,
            amount: 2396,
            account: 'card',
            category: '購物',
            installments: 6,
          ),
        ],
        holdings: const [],
        budgets: const [],
        recurring: const [],
      );
      final wrong = <String>[];
      for (
        var d = DateTime.utc(2026, 9, 5);
        !d.isAfter(DateTime.utc(2027, 4, 30));
        d = d.add(const Duration(days: 1))
      ) {
        now = d;
        final s = CardSummary.of(
          ledger.account('card'),
          book: LedgerCards(ledger),
          today: d,
        );
        if (s.debt + s.pending != 2396) {
          wrong.add('${d.month}/${d.day}: ${s.debt} + ${s.pending}');
        }
        // 2396 of 10000 is 24%; 10000 - 2396 = 7604 left.
        if (s.usedPercent != 24 || s.available != 7604) {
          wrong.add('${d.month}/${d.day}: ${s.usedPercent}% ${s.available}');
        }
      }
      expect(wrong, isEmpty);
    });
  });

  group('edges review 11 found untested', () {
    test('the share taken counts instalments and stops at the whole limit', () {
      final card = _summary(
        entries: [
          _spend('a', 10, 1000),
          _spend('tv', 1, 12000, installments: 6),
        ],
        limit: 10000,
      );
      // Owed 1,000 + 2,000 billed, 10,000 still to bill: 13,000 of
      // 10,000, shown as all of it.
      expect(card.usedShare, 1.0);
      final half = _summary(
        entries: [_spend('tv', 1, 12000, installments: 6)],
        limit: 24000,
      );
      // 2,000 billed + 10,000 to bill = 12,000 of 24,000.
      expect(half.usedShare, 0.5);
    });

    test('a limit of 0 is never near', () {
      expect(_summary(limit: 0).nearLimit, isFalse);
    });

    test('marked this year counts this month; since the close, not the '
        'close day', () {
      final card = _summary(
        entries: [
          // The close of 9/20 itself, then 10/2 of this month.
          _spend(
            'onClose',
            20,
            40,
            type: EntryType.income,
            mark: EntryMark.reward,
          ),
          _spend(
            'thisMonth',
            2,
            60,
            month: 10,
            type: EntryType.income,
            mark: EntryMark.reward,
          ),
        ],
      );
      expect(card.markedThisYear(EntryMark.reward), 100);
      expect(card.markedSinceClose(EntryMark.reward), 60);
    });

    test('one payment is billed once its statement closes', () {
      final card = _summary(entries: [_spend('a', 10, 1000)]);
      expect(card.unbilled, isEmpty);
      // Bought 9/10, billed by the close of 9/20.
      expect(card.periodsBilled(_spend('a', 10, 1000)), 1);
    });

    test('an instalment billed today is billed, not still to bill', () {
      // 3,000 in three from 9/1, looked at on the close of 9/20.
      final card = _summary(
        entries: [_spend('tv', 1, 3000, installments: 3)],
        today: DateTime.utc(2026, 9, 20),
      );
      expect(card.unbilledOf(card.plans.single), 2000);
    });
  });

  test('a card without billing days closes on the 1st, due on the 15th', () {
    final ledger = Ledger(
      today: _today,
      accounts: const [Account('card', '卡', AccountKind.card, 0)],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    // Closed 10/1 (10/4 today), opened 9/2, due 10/15.
    expect(ledger.statementService.statement(ledger.account('card')), (
      DateTime.utc(2026, 9, 2),
      DateTime.utc(2026, 10, 1),
      DateTime.utc(2026, 10, 15),
    ));
  });

  test('a card without billing days shows the 1st and the 15th, and counts '
      'only its own marked entries', () {
    final ledger = Ledger(
      today: _today,
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 1000),
        Account('card', '卡', AccountKind.card, 0),
      ],
      categories: const [],
      entries: [
        Entry(
          id: 'elsewhere',
          date: DateTime.utc(2026, 10, 2),
          type: EntryType.income,
          amount: 50,
          account: 'bank',
          mark: EntryMark.reward,
        ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    final card = CardSummary.of(
      ledger.account('card'),
      book: LedgerCards(ledger),
      today: ledger.today,
    );
    expect((card.closingDay, card.dueDay), (1, 15));
    expect(card.markedThisYear(EntryMark.reward), 0);
  });

  test('a refund dated later cancels nothing still to bill yet (mutation '
      'review 11)', () {
    final card = _summary(
      entries: [
        _spend('tv', 1, 3000, installments: 3),
        Entry(
          id: 'back',
          date: DateTime.utc(2026, 10, 6),
          type: EntryType.income,
          amount: 3000,
          account: 'card',
          category: '購物休閒',
          refundOf: 'tv',
        ),
      ],
    );
    // 1,000 billed on 9/20; 2,000 still to bill until the refund's day.
    expect(card.unbilledOf(card.plans.single), 2000);
  });

  // Review 61: a card closing on the 20th, 12,000 in 6 instalments from
  // 9/10, looked at the day before, on and after the 11/20 closing. On
  // the closing day the period billed tonight already counts (review 48
  // 3), so 第 n 期, 下期 and 剩 agree: next × periods left = left.
  group('review 61: nextBilled and periodsBilled around a closing day', () {
    CardSummary on(int d, {List<Entry> more = const []}) {
      final l = Ledger(
        today: DateTime.utc(2026, 11, d),
        accounts: const [
          Account('bank', '銀行', AccountKind.bank, 100000),
          Account('card', '卡', AccountKind.card, 0, closingDay: 20, dueDay: 5),
        ],
        categories: [],
        entries: [_spend('p', 10, 12000, installments: 6), ...more],
        holdings: const [],
        budgets: const [],
        recurring: const [],
      );
      return CardSummary.of(
        l.account('card'),
        book: LedgerCards(l),
        today: l.today,
      );
    }

    for (final (d, billed, left) in [
      (19, 2, 8000),
      (20, 3, 6000),
      (21, 3, 6000),
    ]) {
      test('11/$d', () {
        final c = on(d);
        final e = c.plans.single;
        expect(
          (c.periodsBilled(e), c.nextBilled(e), c.unbilledOf(e)),
          (billed, 2000, left),
        );
      });
    }

    test('a refund dated on the closing day', () {
      final c = on(
        20,
        more: [
          Entry(
            id: 'r',
            date: DateTime.utc(2026, 11, 20),
            type: EntryType.income,
            amount: 3000,
            account: 'card',
            category: '購物休閒',
            refundOf: 'p',
          ),
        ],
      );
      final e = c.plans.single;
      expect(
        (c.periodsBilled(e), c.nextBilled(e), c.unbilledOf(e)),
        (3, 1000, 3000),
      );
    });
  });

  group('the billing days are read from the schedule (review 81 #6)', () {
    CardSummary of(Account card) {
      final ledger = Ledger(
        today: _today,
        accounts: [card],
        categories: const [],
        entries: const [],
        holdings: const [],
        budgets: const [],
        recurring: const [],
      );
      return CardSummary.of(
        ledger.account(card.id),
        book: LedgerCards(ledger),
        today: ledger.today,
      );
    }

    test('unset: the defaults the ledger bills by', () {
      final card = of(const Account('card', '卡', AccountKind.card, 0));
      expect((card.closingDay, card.dueDay), (1, 15));
    });

    test('changed from the next close on: the days the statement under way '
        'uses (review 85 #4)', () {
      final card = of(
        Account(
          'card',
          '卡',
          AccountKind.card,
          0,
          closingDay: 20,
          dueDay: 5,
          history: [
            CardScheduleChange(
              until: BusinessDate(2026, 12, 20),
              closingDay: 10,
              dueDay: 28,
            ),
          ],
        ),
      );
      // The bill being counted toward closes 12/20 on the new days.
      expect((card.closingDay, card.dueDay), (20, 5));
    });
  });

  test('marked entries are read from this year or the close on, whichever '
      'is first (review 81 #7)', () {
    Entry reward(String id, DateTime date, int amount) => Entry(
      id: id,
      date: date,
      type: EntryType.income,
      amount: amount,
      account: 'card',
      category: '回饋',
      mark: EntryMark.reward,
    );
    final entries = [
      reward('old', DateTime.utc(2025, 6, 1), 1),
      reward('before', DateTime.utc(2026, 12, 15), 10),
      reward('after', DateTime.utc(2026, 12, 22), 100),
      reward('new', DateTime.utc(2027, 1, 5), 1000),
    ];
    // In January the last close (20 December) is before the year.
    final january = _summary(
      entries: entries,
      today: DateTime.utc(2027, 1, 10),
    );
    expect(january.markedThisYear(EntryMark.reward), 1000);
    expect(january.markedSinceClose(EntryMark.reward), 1100);
    // In late December the year began before the close.
    final december = _summary(
      entries: entries.take(3).toList(),
      today: DateTime.utc(2026, 12, 28),
    );
    expect(december.markedThisYear(EntryMark.reward), 110);
    expect(december.markedSinceClose(EntryMark.reward), 100);
  });

  test('a due day changed today: the page, the statement and 我的帳戶 say '
      'the new day (review 85 #4)', () {
    var now = DateTime.utc(2026, 12, 2);
    final ledger = Ledger(
      today: now,
      clock: () => now,
      accounts: const [
        Account('card', '卡', AccountKind.card, 0, closingDay: 25, dueDay: 15),
      ],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    final old = ledger.account('card');
    ledger.accountCommands.updateAccount(old.copyWith(dueDay: 5));
    final card = ledger.account('card');
    final summary = CardSummary.of(
      card,
      book: LedgerCards(ledger),
      today: ledger.today,
    );
    expect((summary.closingDay, summary.dueDay), (25, 5));
    expect(card.dueDay, 5);
    expect(summary.nextClose, DateTime.utc(2026, 12, 25));
  });

  test('本期未出帳 counts a refund of instalments as of its own day, so a '
      'closing day does not jump (review 96 #3)', () {
    var now = DateTime.utc(2026, 3, 15);
    final ledger = Ledger(
      today: now,
      clock: () => now,
      accounts: const [
        Account('card', '卡', AccountKind.card, 0, closingDay: 31, dueDay: 15),
      ],
      categories: const [],
      entries: [
        Entry(
          id: 'tv',
          date: DateTime.utc(2026, 2, 10),
          type: EntryType.expense,
          amount: 10000,
          account: 'card',
          installments: 3,
        ),
        Entry(
          id: 'back',
          date: DateTime.utc(2026, 3, 10),
          type: EntryType.income,
          amount: 4000,
          account: 'card',
          refundOf: 'tv',
        ),
        Entry(
          id: 'lunch',
          date: DateTime.utc(2026, 3, 31),
          type: EntryType.expense,
          amount: 500,
          account: 'card',
        ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    int spentSince() => CardSummary.of(
      ledger.account('card'),
      book: LedgerCards(ledger),
      today: ledger.today,
    ).spentSince;
    // The refund nets with what it cancelled at once.
    expect(spentSince(), 0);
    now = DateTime.utc(2026, 3, 30);
    ledger.checkDay();
    expect(spentSince(), 0);
    // On the closing day today's instalment shrinks; the lunch is all.
    now = DateTime.utc(2026, 3, 31);
    ledger.checkDay();
    expect(spentSince(), 500);
    now = DateTime.utc(2026, 4, 1);
    ledger.checkDay();
    expect(spentSince(), 0);
  });

  group('挪結帳 on a statement a change of days joined moves it as one '
      '(review 96 #1)', () {
    // Closes on the 29th, due on the 12th; on 3/25 the days become 5 /
    // 25, and R59 joins the 3/29 close into 4/5: one statement 3/1-4/5.
    for (final (picked, label) in [
      (DateTime.utc(2026, 4, 3), 'two days earlier'),
      (DateTime.utc(2026, 4, 1), 'four days earlier'),
      (DateTime.utc(2026, 4, 7), 'two days later (review 104 #4)'),
      (
        DateTime.utc(2026, 4, 12),
        'two weeks from the old close (review 106 #1)',
      ),
    ]) {
      test(label, () {
        var now = DateTime.utc(2026, 3, 25);
        final ledger = Ledger(
          today: now,
          clock: () => now,
          accounts: const [
            Account(
              'card',
              '卡',
              AccountKind.card,
              0,
              closingDay: 29,
              dueDay: 12,
            ),
          ],
          categories: const [],
          entries: const [],
          holdings: const [],
          budgets: const [],
          recurring: const [],
        );
        CardSummary summary() => CardSummary.of(
          ledger.account('card'),
          book: LedgerCards(ledger),
          today: ledger.today,
        );
        ledger.accountCommands.updateAccount(
          ledger.account('card').copyWith(closingDay: 5, dueDay: 25),
        );
        final joined = summary();
        expect(joined.nextClose, DateTime.utc(2026, 4, 5));
        expect(ledger.account('card').closeMoveRange(joined.scheduledClose), (
          DateTime.utc(2026, 3, 29),
          DateTime.utc(2026, 4, 12),
        ));
        // The day marked is the bank's, the close on the new days.
        expect(
          LedgerCards(ledger)
              .scheduledDay(ledger.account('card'), joined.scheduledClose),
          DateTime.utc(2026, 4, 5),
        );
        ledger.accountCommands.moveClose('card', joined.scheduledClose, picked);
        expect(summary().nextClose, picked);
        // The day after the moved close, and two days after the 4/5 the
        // new days have: still the one statement, the next a month on.
        for (final day in [
          picked.add(const Duration(days: 1)),
          if (picked.isBefore(DateTime.utc(2026, 4, 7)))
            DateTime.utc(2026, 4, 7),
        ]) {
          now = day;
          ledger.checkDay();
          final s = summary();
          expect(
            (s.start, s.end, s.due),
            // Due as the new days have it, as 設定 says (review 106 #1).
            (DateTime.utc(2026, 3, 1), picked, DateTime.utc(2026, 4, 25)),
          );
          expect(s.dueDay, s.due.day);
          expect(s.nextClose, DateTime.utc(2026, 5, 5));
        }
      });
    }
  });
}
