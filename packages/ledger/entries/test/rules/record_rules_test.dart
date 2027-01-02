import 'package:ledger_entries/model/capture.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:ledger_entries/rules.dart';
import 'package:test/test.dart';

List<Type> _types(List<RecordIssue> issues) => [
  for (final i in issues) i.runtimeType,
];

void main() {
  group('recurring items', () {
    List<Type> recurring({
      int amount = 390,
      int every = 1,
      int day = 15,
      DateTime? start,
      DateTime? end,
    }) => _types(
      recurringIssues(
        amount: amount,
        every: every,
        day: day,
        start: start,
        end: end,
      ),
    );

    test('a monthly item on the 15th is kept', () {
      expect(recurring(), isEmpty);
    });
    test('an amount of nothing is refused', () {
      expect(recurring(amount: 0), [MissingAmount]);
      // An amount, not a trade's shares or price.
      final issue = recurringIssues(amount: 0, every: 1, day: 15).single;
      expect((issue as MissingAmount).trade, isFalse);
    });
    test('every 0 or fewer is refused, every 1 kept', () {
      expect(recurring(every: 0), [IntervalTooSmall]);
      expect(recurring(every: -3), [IntervalTooSmall]);
    });
    test('day 0 and day 32 are refused, 1 and 31 kept', () {
      expect(recurring(day: 0), [DayOutOfRange]);
      expect(recurring(day: 32), [DayOutOfRange]);
      expect(recurring(day: 1), isEmpty);
      expect(recurring(day: 31), isEmpty);
    });
    test('an end before the start is refused, the same day kept', () {
      final start = DateTime.utc(2026, 5, 1);
      expect(recurring(start: start, end: DateTime.utc(2026, 4, 30)), [
        EndsBeforeStart,
      ]);
      expect(recurring(start: start, end: start), isEmpty);
    });
    test('an amount above the most kept is refused', () {
      // 99,999,999,999 is the most in any currency (US cents).
      expect(
        _types(recurringShapeIssues(amount: 100000000000, every: 1, day: 5)),
        [AmountTooLarge],
      );
      expect(
        recurringShapeIssues(amount: 99999999999, every: 1, day: 5),
        isEmpty,
      );
      expect(_types(recurringIssues(amount: 100000000000, every: 1, day: 5)), [
        AmountTooLarge,
      ]);
    });
    test('read back, an amount of nothing still reads; below it does not', () {
      expect(recurringShapeIssues(every: 1, day: 5), isEmpty);
      expect(_types(recurringShapeIssues(amount: -1, every: 0, day: 40)), [
        MissingAmount,
        IntervalTooSmall,
        DayOutOfRange,
      ]);
    });
  });

  group('archiving', () {
    test('a person who owes, or is owed, is not archived; settled, they '
        'are', () {
      expect(
        _types(archiveIssues(kind: AccountKind.receivable, balance: 5000)),
        [ArchivedOwing],
      );
      expect(_types(archiveIssues(kind: AccountKind.receivable, balance: -1)), [
        ArchivedOwing,
      ]);
      expect(archiveIssues(kind: AccountKind.receivable, balance: 0), isEmpty);
    });
    test('any other account is archived with its balance', () {
      for (final kind in AccountKind.values) {
        if (kind == AccountKind.receivable) continue;
        expect(
          archiveIssues(kind: kind, balance: 5000),
          isEmpty,
          reason: '$kind',
        );
      }
    });
  });

  group('accounts', () {
    test('a named card on the 25th, due the 10th, limit 80,000 is kept', () {
      expect(
        accountIssues(name: '信用卡', closingDay: 25, dueDay: 10, limit: 80000),
        isEmpty,
      );
    });
    test('a name of only spaces is refused', () {
      expect(_types(accountIssues(name: '  ')), [BlankName]);
    });
    test('no name given is not checked', () {
      expect(accountIssues(), isEmpty);
    });
    test('days outside 1 to 31 are refused', () {
      expect(_types(accountIssues(closingDay: 0)), [ClosingDayOutOfRange]);
      expect(_types(accountIssues(dueDay: 32)), [DueDayOutOfRange]);
      expect(accountIssues(closingDay: 31, dueDay: 1), isEmpty);
    });
    test('a credit limit below nothing is refused, nothing kept', () {
      expect(_types(accountIssues(limit: -1)), [NegativeCreditLimit]);
      expect(accountIssues(limit: 0), isEmpty);
    });
    test('a credit limit above the most kept is refused', () {
      // 99,999,999,999 is the most in any currency (US cents).
      expect(_types(accountShapeIssues(limit: 100000000000)), [AmountTooLarge]);
      expect(accountShapeIssues(limit: 99999999999), isEmpty);
      expect(_types(accountShapeIssues(opening: -100000000000)), [
        AmountTooLarge,
      ]);
      expect(accountShapeIssues(opening: -99999999999), isEmpty);
    });
    test('a loan rate below nothing is refused, written or read back; '
        'no interest is kept', () {
      expect(_types(accountIssues(loanRate: -1)), [NegativeLoanRate]);
      expect(_types(accountShapeIssues(loanRate: -215)), [NegativeLoanRate]);
      expect(accountIssues(loanRate: 0), isEmpty);
      expect(accountShapeIssues(loanRate: 215), isEmpty);
    });
    test('a loan rate above 100% is taken for a typo and refused, '
        'written or read back; 100% itself is kept', () {
      // 100% is 10000 hundredths of a percent; 100.01% is 10001.
      expect(_types(accountIssues(loanRate: 10001)), [LoanRateTooHigh]);
      expect(_types(accountShapeIssues(loanRate: 12000)), [LoanRateTooHigh]);
      expect(
        accountShapeIssues(loanRate: 10001).single,
        isA<LoanRateTooHigh>().having((i) => i.max, 'max', 10000),
      );
      expect(accountIssues(loanRate: 10000), isEmpty);
      expect(accountShapeIssues(loanRate: 10000), isEmpty);
    });
    test('read back, the name is not asked for', () {
      expect(accountShapeIssues(), isEmpty);
      expect(_types(accountShapeIssues(closingDay: 0)), [ClosingDayOutOfRange]);
    });
  });

  test('a purchase read from outside is of an amount an entry may have', () {
    List<Type> found(int amount, {String? currency, String? text}) => _types(
      captureIssues(
        Capture(
          id: 'c',
          amount: amount,
          at: DateTime.utc(2026, 12, 20),
          merchant: '',
          text: text,
          sources: const [CaptureSource('c', 'bank')],
        ),
        currency: currency,
      ),
    );
    expect(found(75, currency: 'TWD'), isEmpty);
    expect(found(0), [MissingAmount]);
    // The message itself, which no reader could read.
    expect(found(0, text: '消費 US\$10'), isEmpty);
    expect(found(1000000000, currency: 'TWD'), [AmountTooLarge]);
    expect(found(1000000000), isEmpty);
    expect(found(100000000000), [AmountTooLarge]);
  });

  test('a trade read from outside is a whole one', () {
    List<Type> found({
      String name = '台灣範例',
      String? code = '9901',
      int shares = 1000,
      int amount = 50000,
      double? price = 50,
      int fee = 20,
      int tax = 0,
    }) => _types(
      captureIssues(
        Capture.traded(
          id: 'c',
          at: DateTime.utc(2026, 12, 18),
          trade: CaptureTrade(
            sell: false,
            name: name,
            code: code,
            shares: shares,
            price: price,
            amount: amount,
            fee: fee,
            tax: tax,
          ),
          text: '買進',
          sources: const [CaptureSource('c', 'statement')],
        ),
        currency: 'TWD',
      ),
    );
    expect(found(), isEmpty);
    expect(found(name: ''), isEmpty);
    expect(found(code: null), isEmpty);
    expect(found(name: '', code: null), [MissingHolding]);
    expect(found(shares: 0), [MissingShares]);
    expect(found(shares: 1000000001), [SharesTooLarge]);
    expect(found(amount: 0), [MissingAmount]);
    expect(found(amount: 1000000000001), [AmountTooLarge]);
    expect(found(price: null), isEmpty);
    for (final none in [0.0, -1.0, double.infinity, double.nan]) {
      expect(found(price: none), [MissingAmount], reason: '$none');
    }
    expect(found(fee: -1), [NegativeCharge]);
    expect(found(tax: -1), [NegativeCharge]);
  });

  group('savings goals', () {
    DateTime month(int m) => DateTime.utc(2026, m);
    Goal goal({
      String name = '旅行',
      int target = 1000,
      int opening = 0,
      DateTime? due,
      List<int> puts = const [],
    }) => Goal(
      id: 'g',
      name: name,
      icon: 'plane',
      color: 0,
      target: target,
      since: month(5),
      due: due,
      opening: opening,
      puts: [for (final amount in puts) GoalPut(month(6), amount)],
    );

    test('one with a name and a target is kept, due this month or never', () {
      expect(goalIssues(goal()), isEmpty);
      expect(goalIssues(goal(due: month(5))), isEmpty);
    });
    test('a blank name is refused; read back it is not asked for', () {
      expect(_types(goalIssues(goal(name: '  '))), [BlankGoalName]);
      expect(goalShapeIssues(goal(name: '')), isEmpty);
    });
    test('a target of nothing is refused', () {
      expect(_types(goalIssues(goal(target: 0))), [MissingGoalTarget]);
    });
    test('a target, or money in it, above the most kept is refused', () {
      expect(_types(goalIssues(goal(target: 100000000000))), [AmountTooLarge]);
      expect(_types(goalIssues(goal(opening: 100000000000))), [AmountTooLarge]);
      expect(_types(goalIssues(goal(opening: 99999999999, puts: [1, -5]))), [
        AmountTooLarge,
      ]);
      expect(goalIssues(goal(target: 99999999999)), isEmpty);
    });
    test('a month before the one it was set in is refused', () {
      expect(_types(goalIssues(goal(due: month(4)))), [GoalDueBeforeStart]);
    });
    test('never below nothing, not even for a while', () {
      expect(_types(goalIssues(goal(opening: -1))), [GoalOverdrawn]);
      expect(_types(goalIssues(goal(opening: 5, puts: [-6, 9]))), [
        GoalOverdrawn,
      ]);
      expect(goalIssues(goal(opening: 5, puts: [-5, 9])), isEmpty);
    });
  });

  group('budgets', () {
    test('a limit of 0 warning at 80% is kept', () {
      expect(budgetIssues(limit: 0, warning: 80), isEmpty);
    });
    test('a limit below nothing is refused', () {
      expect(_types(budgetIssues(limit: -1, warning: 80)), [
        NegativeBudgetLimit,
      ]);
    });
    test('a limit above the most kept is refused', () {
      expect(_types(budgetIssues(limit: 100000000000, warning: 80)), [
        AmountTooLarge,
      ]);
    });
    test('a warning share outside 1% to 100% is refused', () {
      expect(_types(budgetIssues(limit: 1, warning: 0)), [WarningOutOfRange]);
      expect(_types(budgetIssues(limit: 1, warning: 101)), [WarningOutOfRange]);
      expect(budgetIssues(limit: 1, warning: 1), isEmpty);
      expect(budgetIssues(limit: 1, warning: 100), isEmpty);
    });
  });

  group('a currency\'s own most, as it is written', () {
    // NT\$ keeps whole dollars: 999,999,999 at most; US\$ cents, a hundred
    // times as many units.
    const ntMost = 999999999;
    test('a recurring item in NT\$ no larger than an entry of it may be', () {
      expect(
        recurringIssues(amount: ntMost, every: 1, day: 5, currency: 'TWD'),
        isEmpty,
      );
      expect(
        recurringIssues(amount: ntMost + 1, every: 1, day: 5, currency: 'TWD'),
        [isA<AmountTooLarge>().having((a) => a.max, 'max', ntMost)],
      );
      expect(
        recurringIssues(amount: ntMost + 1, every: 1, day: 5, currency: 'USD'),
        isEmpty,
      );
    });
    test('a credit limit and an opening balance of the account\'s '
        'currency', () {
      expect(_types(accountIssues(limit: ntMost + 1, currency: 'TWD')), [
        AmountTooLarge,
      ]);
      expect(accountIssues(limit: ntMost, currency: 'TWD'), isEmpty);
      expect(
        _types(accountShapeIssues(opening: -(ntMost + 1), currency: 'TWD')),
        [AmountTooLarge],
      );
      expect(accountIssues(limit: ntMost + 1, currency: 'USD'), isEmpty);
    });
    test('a budget in the home currency', () {
      expect(
        _types(budgetIssues(limit: ntMost + 1, warning: 80, currency: 'TWD')),
        [AmountTooLarge],
      );
      expect(
        budgetIssues(limit: ntMost, warning: 80, currency: 'TWD'),
        isEmpty,
      );
    });
    test('read back with no currency, any currency\'s most still reads', () {
      expect(budgetIssues(limit: ntMost + 1, warning: 80), isEmpty);
      expect(accountShapeIssues(limit: ntMost + 1), isEmpty);
      expect(
        recurringShapeIssues(amount: ntMost + 1, every: 1, day: 5),
        isEmpty,
      );
    });
  });
}
