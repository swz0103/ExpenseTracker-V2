import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/credit_cards.dart' show CardScheduleChange;
import 'package:ledger_accounts/billing.dart';
import 'package:ledger_accounts/model/account.dart';
import 'package:ledger_entries/model.dart' show AccountKind, Entry, EntryType;
import 'package:test/test.dart';

import '../support/by_own_days.dart';

/// What a policy answers of a card beyond its statements: the last
/// one closed, the days before a change, what a purchase has billed.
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

  test('the last statement closed by a day, and the days before a change', () {
    expect(policy.closedBy(card, utcDay(2026, 4, 1)).$2, utcDay(2026, 3, 25));
    expect(policy.closedBy(card, utcDay(2026, 3, 25)).$2, utcDay(2026, 3, 25));
    final changed = Account(
      'card',
      '信用卡',
      AccountKind.card,
      0,
      closingDay: 25,
      dueDay: 10,
      history: [
        CardScheduleChange(
          until: BusinessDate(2026, 4, 25),
          closingDay: 5,
          dueDay: 20,
        ),
      ],
    );
    expect(policy.billingDays(changed), (closing: 25, due: 10));
    expect(policy.billingDays(changed, close: utcDay(2026, 3, 5)), (
      closing: 5,
      due: 20,
    ));
    expect(policy.billingDays(changed, close: utcDay(2026, 5, 25)), (
      closing: 25,
      due: 10,
    ));
  });

  test('a purchase is billed once its statement has closed', () {
    final e = Entry(
      id: 'e',
      date: utcDay(2026, 3, 20),
      type: EntryType.expense,
      amount: 300,
      account: 'card',
    );
    expect(policy.billedPeriods(card, e, utcDay(2026, 3, 24)), 0);
    expect(policy.billedPeriods(card, e, utcDay(2026, 3, 25)), 1);
  });
}
