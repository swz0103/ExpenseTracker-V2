import 'package:ledger_accounts/billing.dart';
import 'package:ledger_accounts/model/account.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:test/test.dart';

import 'support/by_own_days.dart';

/// Which statement a day is on, by a card's own closing and due days.
void main() {
  const BillingPolicy policy = ByOwnDays();
  // Closes on the 25th, due on the 10th of the next month.
  const card = Account(
    'card',
    '信用卡',
    AccountKind.card,
    0,
    closingDay: 25,
    dueDay: 10,
  );

  test('a day up to the close is on that statement, due the next month', () {
    // 3/25 is the closing day itself: on the statement of 2/26–3/25.
    expect(policy.statementOf(card, utcDay(2026, 3, 25)), (
      utcDay(2026, 2, 26),
      utcDay(2026, 3, 25),
      utcDay(2026, 4, 10),
    ));
    // 3/26, a day after: on the next one, closing 4/25, due 5/10.
    expect(policy.statementOf(card, utcDay(2026, 3, 26)), (
      utcDay(2026, 3, 26),
      utcDay(2026, 4, 25),
      utcDay(2026, 5, 10),
    ));
  });

  test('a close past the month\'s end falls on its last day', () {
    const endOfMonth = Account(
      'eom',
      '月底卡',
      AccountKind.card,
      0,
      closingDay: 31,
      dueDay: 15,
    );
    // 2026 is not a leap year: February closes on the 28th.
    expect(policy.statementOf(endOfMonth, utcDay(2026, 2, 10)), (
      utcDay(2026, 2, 1),
      utcDay(2026, 2, 28),
      utcDay(2026, 3, 15),
    ));
  });

  test('a due day later in the month than the close is due that month', () {
    const early = Account(
      'early',
      '月初卡',
      AccountKind.card,
      0,
      closingDay: 5,
      dueDay: 20,
    );
    expect(
      policy.statementOf(early, utcDay(2026, 3, 1)).$3,
      utcDay(2026, 3, 20),
    );
  });
}
