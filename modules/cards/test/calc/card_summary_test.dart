import 'package:domain/credit_cards.dart' show BillDue;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart' show Account;
import 'package:ledger_cards/src/calc/card_summary.dart';
import 'package:ledger_entries/model.dart';

import '../support/fake_cards.dart';

CardSummary _of(FakeCards book) =>
    CardSummary.of(book.card, book: book, today: today);

const _card = Account(
  'card',
  '日常卡',
  AccountKind.card,
  0,
  closingDay: 20,
  dueDay: 5,
  limit: 10000,
);

void main() {
  test('the statement, what is owed on it and where it stands are the '
      'book\'s', () {
    final s = _of(FakeCards(card: _card, owed: 1200, debt: 3000));
    expect(
      (s.start, s.end, s.due),
      (
        DateTime.utc(2026, 9, 21),
        DateTime.utc(2026, 10, 20),
        DateTime.utc(2026, 11, 5),
      ),
    );
    expect(s.owed, 1200);
    expect(s.billStatus, isA<BillDue>());
    expect(s.debt, 3000);
    expect(s.payBy.value.day, 5);
  });

  test('the cycle under way runs to the next close the policy gives, and '
      'its days are the policy\'s', () {
    final s = _of(FakeCards(card: _card));
    expect(s.nextClose, DateTime.utc(2026, 11, 20));
    expect((s.cycleDays, s.daysGone), (31, 5));
    expect((s.closingDay, s.dueDay), (20, 5));
    // Not moved: the close was due when it comes.
    expect(s.scheduledClose, s.nextClose);
  });

  test("the billing days are the policy's, not the card's own fields: a "
      'card with none set bills by what the policy resolves', () {
    const plain = Account('card', '日常卡', AccountKind.card, 0, limit: 10000);
    final s = _of(FakeCards(card: plain));
    // FixedBilling closes on the 20th, due on the 5th; the card says none.
    expect((plain.closingDay, plain.dueDay), (null, null));
    expect((s.closingDay, s.dueDay), (20, 5));
  });

  test('a moved close is said with the day it was due', () {
    final card = _card.copyWith(
      closes: {
        DateTime.utc(2026, 10, 20): DateTime.utc(2026, 10, 18),
        DateTime.utc(2026, 11, 23): DateTime.utc(2026, 11, 20),
      },
    );
    expect(
      _of(FakeCards(card: card)).scheduledClose,
      DateTime.utc(2026, 11, 23),
    );
  });

  test('what was owed when the card was added and is not billed is spent '
      'since the close', () {
    final card = _card.copyWith(
      opening: -5000,
      unbilledOpening: (owed: 5000, on: DateTime.utc(2026, 10, 22)),
    );
    final s = _of(
      FakeCards(
        card: card,
        entries: [spend('lunch', DateTime.utc(2026, 10, 24), 120)],
      ),
    );
    expect((s.openedWith, s.spentSince), (5000, 5120));
  });

  test('spent since the close, the instalments still to bill and the '
      'credit left', () {
    final tv = spend('tv', DateTime.utc(2026, 8, 1), 3000, installments: 3);
    final s = _of(
      FakeCards(
        card: _card,
        debt: 6000,
        plans: [tv],
        entries: [
          spend('old', DateTime.utc(2026, 10, 2), 100),
          spend('a', DateTime.utc(2026, 10, 21), 500),
          spend(
            'back',
            DateTime.utc(2026, 10, 22),
            200,
            type: EntryType.income,
          ),
        ],
      ),
    );
    expect([for (final e in s.unbilled) e.id], ['back', 'a']);
    expect(s.spentSince, 300);
    expect(s.plans, [tv]);
    expect(
      (s.periodsBilled(tv), s.nextBilled(tv), s.unbilledOf(tv)),
      (2, 1000, 1000),
    );
    expect(s.pending, 1000);
    expect(s.available, 3000);
    expect(s.usedShare, closeTo(0.7, 1e-9));
    expect(s.usedPercent, 70);
    expect(s.nearLimit, isFalse);
  });

  test('near the limit from 80% taken, instalments to bill included', () {
    expect(_of(FakeCards(card: _card, debt: 7999)).nearLimit, isFalse);
    expect(_of(FakeCards(card: _card, debt: 8000)).nearLimit, isTrue);
    expect(_of(FakeCards(card: _card, debt: 12000)).usedShare, 1);
  });

  test('an overpaid card has used none of its limit, not a share below '
      'zero', () {
    final s = _of(FakeCards(card: _card, debt: -300));
    expect((s.usedShare, s.usedPercent, s.nearLimit), (0, 0, false));
    expect(s.available, 10300);
  });

  test('without a limit, or with none to take, nothing is left or used', () {
    for (final limit in [null, 0]) {
      final s = _of(
        FakeCards(
          card: Account(
            'card',
            '日常卡',
            AccountKind.card,
            0,
            closingDay: 20,
            dueDay: 5,
            limit: limit,
          ),
          debt: 100,
        ),
      );
      expect((s.usedShare, s.usedPercent, s.nearLimit), (null, null, false));
    }
    final none = _of(
      FakeCards(card: const Account('card', '日常卡', AccountKind.card, 0)),
    );
    expect((none.limit, none.available), (null, null));
  });

  test('cashback and fees this year and since the close, a refund of one '
      'taking back what it gave', () {
    final fee = spend(
      'fee',
      DateTime.utc(2026, 3, 1),
      1800,
      mark: EntryMark.annualFee,
    );
    final s = _of(
      FakeCards(
        card: _card,
        entries: [
          spend(
            'last',
            DateTime.utc(2025, 12, 1),
            7,
            mark: EntryMark.reward,
            type: EntryType.income,
          ),
          fee,
          spend(
            'r1',
            DateTime.utc(2026, 5, 1),
            50,
            mark: EntryMark.reward,
            type: EntryType.income,
          ),
          spend(
            'waived',
            DateTime.utc(2026, 5, 2),
            1800,
            type: EntryType.income,
            refundOf: 'fee',
          ),
          spend(
            'other',
            DateTime.utc(2026, 10, 22),
            9,
            mark: EntryMark.reward,
            type: EntryType.income,
            account: 'bank',
          ),
          spend(
            'r2',
            DateTime.utc(2026, 10, 23),
            30,
            mark: EntryMark.reward,
            type: EntryType.income,
          ),
          spend(
            'ahead',
            DateTime.utc(2026, 10, 30),
            1000,
            mark: EntryMark.reward,
            type: EntryType.income,
          ),
          spend('plain', DateTime.utc(2026, 10, 24), 5),
        ],
      ),
    );
    expect(s.markedThisYear(EntryMark.reward), 80);
    expect(s.markedSinceClose(EntryMark.reward), 30);
    expect(s.markedThisYear(EntryMark.annualFee), 0);
    expect(s.markedSinceClose(EntryMark.annualFee), 0);
  });

  test('in January the walk starts at the close, before the year; the '
      "year's first day is this year's", () {
    final s = CardSummary.of(
      _card,
      book: FakeCards(
        card: _card,
        entries: [
          spend(
            'dec',
            DateTime.utc(2026, 10, 22),
            40,
            mark: EntryMark.reward,
            type: EntryType.income,
          ),
          spend(
            'new year',
            DateTime.utc(2027, 1, 1),
            5,
            mark: EntryMark.reward,
            type: EntryType.income,
          ),
        ],
      ),
      today: DateTime.utc(2027, 1, 2),
    );
    expect(s.markedThisYear(EntryMark.reward), 5);
    expect(s.markedSinceClose(EntryMark.reward), 45);
  });

  test("a marked entry of another account is not the card's, though the "
      'book answers it among the card\'s', () {
    final s = _of(
      FakeCards(
        card: _card,
        entries: [
          spend(
            'bank fee',
            DateTime.utc(2026, 10, 22),
            1800,
            mark: EntryMark.annualFee,
            account: 'bank',
          ),
          spend(
            'fee',
            DateTime.utc(2026, 10, 23),
            300,
            mark: EntryMark.annualFee,
          ),
        ],
      ),
    );
    expect(s.markedThisYear(EntryMark.annualFee), 300);
    expect(s.markedSinceClose(EntryMark.annualFee), 300);
  });

  test('the entries its buttons start', () {
    final owing = _of(FakeCards(card: _card, owed: 1200));
    final pay = owing.payment!;
    expect(
      (pay.type, pay.account, pay.to, pay.amount, pay.note),
      (EntryType.transfer, 'bank', 'card', 1200, '日常卡繳款'),
    );
    expect(_of(FakeCards(card: _card)).payment, isNull);
    final spending = owing.spending;
    expect(
      (spending.type, spending.account, spending.date),
      (EntryType.expense, 'card', today),
    );
    final reward = owing.extra(EntryType.income);
    expect(
      (reward.category, reward.note, reward.mark),
      (otherIncomeCategory, '日常卡回饋', EntryMark.reward),
    );
    expect(reward.tags, ['回饋']);
    final fee = owing.extra(EntryType.expense);
    expect(
      (fee.category, fee.note, fee.mark),
      (feeCategory, '日常卡年費', EntryMark.annualFee),
    );
    expect(fee.tags, ['年費']);
  });

  group('on the real schedule, at month ends, in short months and leap '
      'years', () {
    CardSummary on(int closing, int due, DateTime day) {
      final card = _card.copyWith(closingDay: closing, dueDay: due);
      final book = FakeCards(
        card: card,
        billing: const ScheduleOfDays(),
        today: day,
      );
      return CardSummary.of(card, book: book, today: day);
    }

    test('a card due the day after a close of the 30th is due the day '
        'after the close in February too, leap year or not', () {
      for (final (day, close, due) in [
        (
          DateTime.utc(2027, 2, 10),
          DateTime.utc(2027, 1, 30),
          DateTime.utc(2027, 1, 31),
        ),
        (
          DateTime.utc(2027, 3, 5),
          DateTime.utc(2027, 2, 28),
          DateTime.utc(2027, 3, 1),
        ),
        (
          DateTime.utc(2028, 3, 5),
          DateTime.utc(2028, 2, 29),
          DateTime.utc(2028, 3, 1),
        ),
        (
          DateTime.utc(2027, 5, 5),
          DateTime.utc(2027, 4, 30),
          DateTime.utc(2027, 5, 1),
        ),
      ]) {
        final s = on(30, 31, day);
        expect((s.end, s.due), (close, due), reason: '$day');
      }
    });

    test('every closing day of the 28th to the 31st with a due day after '
        'it, or early the next month, in every month of 2027 and 2028', () {
      for (var closing = 28; closing <= 31; closing++) {
        for (final due in [5, 15, 29, 30, 31]) {
          for (final year in [2027, 2028]) {
            for (var month = 1; month <= 12; month++) {
              // A few days into the month: the last statement closed in
              // the month before.
              final s = on(closing, due, DateTime.utc(year, month, 10));
              final why = '$closing/$due on $year-$month-10';
              final last = DateTime.utc(year, month, 0).day;
              expect(s.end.day, closing < last ? closing : last, reason: why);
              expect(s.end.month, month == 1 ? 12 : month - 1, reason: why);
              final gap = s.due.difference(s.end).inDays;
              if (due > closing) {
                // Due after the close by at most as many days as set.
                expect(gap, inInclusiveRange(1, due - closing), reason: why);
              } else {
                // Due the month after the close, never more than a month on.
                expect(s.due.month, month, reason: why);
                expect(gap, inInclusiveRange(1, 31), reason: why);
              }
              expect(
                s.nextClose.isAfter(s.due) || due <= closing,
                isTrue,
                reason: why,
              );
              expect(s.cycleDays, inInclusiveRange(28, 31), reason: why);
            }
          }
        }
      }
    });
  });
}
