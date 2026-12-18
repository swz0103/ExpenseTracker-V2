import 'package:expense_tracker/src/app/ledger_cards.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_cards/testing.dart';

/// Review 104 #3: a plan running when the card's billing days change
/// bills one instalment on every statement after, on the new days.
void main() {
  DateTime d(int month, int day) => DateTime.utc(2026, month, day);

  /// A card closing on [closing], due on [due], with [amount] in [count]
  /// instalments bought on 3/10, its days changed on [changedOn] to
  /// [newClosing] and [newDue].
  (Ledger, void Function(DateTime)) book({
    required int closing,
    required int due,
    required int amount,
    required int count,
    required DateTime changedOn,
    required int newClosing,
    required int newDue,
  }) {
    var now = changedOn;
    final ledger = Ledger(
      today: now,
      clock: () => now,
      accounts: [
        Account(
          'card',
          '卡',
          AccountKind.card,
          0,
          closingDay: closing,
          dueDay: due,
        ),
      ],
      categories: const [],
      entries: [
        Entry(
          id: 'tv',
          date: d(3, 10),
          type: EntryType.expense,
          amount: amount,
          account: 'card',
          installments: count,
        ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    ledger.accountCommands.updateAccount(
      ledger.account('card').copyWith(closingDay: newClosing, dueDay: newDue),
    );
    return (
      ledger,
      (day) {
        now = day;
        ledger.checkDay();
      },
    );
  }

  /// What each statement closed on [closes] owes, read the day after it.
  List<int> owed(Ledger ledger, void Function(DateTime) at, List<DateTime> c) {
    return [
      for (final close in c)
        () {
          at(close.add(const Duration(days: 1)));
          final card = ledger.account('card');
          final (_, end, _) = ledger.statementService.statement(card);
          expect(end, close);
          final (start, _, _) = ledger.statementService.statement(card);
          final before = ledger.balanceService.balance(
            'card',
            until: start.subtract(const Duration(days: 1)),
          );
          return before - ledger.balanceService.balance('card', until: end);
        }(),
    ];
  }

  test('29 to 5, after the old close: one instalment a statement', () {
    final (ledger, at) = book(
      closing: 29,
      due: 12,
      amount: 9000,
      count: 3,
      changedOn: d(3, 30),
      newClosing: 5,
      newDue: 25,
    );
    final steps = ledger
        .account('card')
        .billingSteps(ledger.entries.byId('tv')!);
    expect([for (final (day, _) in steps) day], [d(3, 29), d(4, 5), d(5, 5)]);
    expect(owed(ledger, at, [d(3, 29), d(4, 5), d(5, 5), d(6, 5)]), [
      3000,
      3000,
      3000,
      0,
    ]);
  });

  test('29 to 5, an amount that does not divide: the first instalment '
      'carries what is left over', () {
    final (ledger, at) = book(
      closing: 29,
      due: 12,
      amount: 10000,
      count: 3,
      changedOn: d(3, 30),
      newClosing: 5,
      newDue: 25,
    );
    // 10,000 / 3 = 3,333 each, the NT$1 left over on 第 1 期.
    expect(owed(ledger, at, [d(3, 29), d(4, 5), d(5, 5), d(6, 5)]), [
      3334,
      3333,
      3333,
      0,
    ]);
  });

  test('29 to 5, joined into the new close: the instalments follow it', () {
    final (ledger, at) = book(
      closing: 29,
      due: 12,
      amount: 9000,
      count: 3,
      changedOn: d(3, 25),
      newClosing: 5,
      newDue: 25,
    );
    expect(owed(ledger, at, [d(4, 5), d(5, 5), d(6, 5)]), [3000, 3000, 3000]);
    // On 4/29, the old closing day, nothing more is billed: 第 1 期.
    at(d(4, 29));
    final s = CardSummary.of(
      ledger.account('card'),
      book: LedgerCards(ledger),
      today: ledger.today,
    );
    final tv = s.plans.single;
    expect((s.periodsBilled(tv), s.debt, s.pending), (1, 3000, 6000));
  });

  test('31 to 30: no statement without one, none with two', () {
    final (ledger, at) = book(
      closing: 31,
      due: 15,
      amount: 8000,
      count: 4,
      changedOn: d(4, 5),
      newClosing: 30,
      newDue: 15,
    );
    expect(owed(ledger, at, [d(3, 31), d(4, 30), d(5, 30), d(6, 30)]), [
      2000,
      2000,
      2000,
      2000,
    ]);
  });

  test('a plan imported near the year 9999 reads, its last periods billed '
      'on the last close there (review 106 #3)', () {
    final ledger = Ledger(
      today: DateTime.utc(9999, 12, 20),
      accounts: const [
        Account('card', '卡', AccountKind.card, 0, closingDay: 5, dueDay: 25),
      ],
      categories: const [],
      entries: [
        Entry(
          id: 'far',
          date: DateTime.utc(9999, 10, 10),
          type: EntryType.expense,
          amount: 3000,
          account: 'card',
          installments: 3,
        ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    expect(ledger.balanceService.balance('card'), -3000);
  });
}
