import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/credit_cards.dart' show CardSchedule, CardScheduleChange;
import 'package:ledger_accounts/billing.dart';
import 'package:ledger_accounts/model/account.dart';
import 'package:ledger_entries/model.dart' show AccountKind, Entry, EntryType;
import 'package:test/test.dart';

/// A policy that bills a card by its own days, as the app's does: the
/// card's [Account.closingDay], [Account.dueDay] and [Account.history]
/// read as domain's [CardSchedule]. Moved closes and instalments are the
/// app's (`ScheduleBilling`, tested with the app's cards).
final class _ByOwnDays implements BillingPolicy {
  const _ByOwnDays();

  CardSchedule _of(Account card) => CardSchedule(
    closingDay: card.closingDay ?? CardSchedule.defaultClosingDay,
    dueDay: card.dueDay ?? CardSchedule.defaultDueDay,
    history: card.history,
  );

  @override
  BillingDays billingDays(Account card, {DateTime? close}) {
    final schedule = _of(card);
    if (close == null) {
      return (closing: schedule.closingDay, due: schedule.dueDay);
    }
    final day = BusinessDate.of(close);
    return (closing: schedule.closingDayOn(day), due: schedule.dueDayOn(day));
  }

  @override
  (DateTime, DateTime, DateTime) statementOf(Account card, DateTime day) {
    final cycle = _of(card).cycleFor(BusinessDate.of(day));
    return (
      cycle.startsAfter.asUtcMidnight.add(const Duration(days: 1)),
      cycle.closesOn.asUtcMidnight,
      cycle.dueOn.asUtcMidnight,
    );
  }

  @override
  (DateTime, DateTime, DateTime) closedBy(Account card, DateTime day) =>
      statementOf(
        card,
        _of(card).lastCloseOn(BusinessDate.of(day)).asUtcMidnight,
      );

  @override
  int billedPeriods(Account card, Entry e, DateTime at) =>
      statementOf(card, e.date).$2.isAfter(at) ? 0 : 1;
}

DateTime _d(int year, int month, int day) => DateTime.utc(year, month, day);

void main() {
  const BillingPolicy policy = _ByOwnDays();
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
    expect(policy.statementOf(card, _d(2026, 3, 25)), (
      _d(2026, 2, 26),
      _d(2026, 3, 25),
      _d(2026, 4, 10),
    ));
    // 3/26, a day after: on the next one, closing 4/25, due 5/10.
    expect(policy.statementOf(card, _d(2026, 3, 26)), (
      _d(2026, 3, 26),
      _d(2026, 4, 25),
      _d(2026, 5, 10),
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
    expect(policy.statementOf(endOfMonth, _d(2026, 2, 10)), (
      _d(2026, 2, 1),
      _d(2026, 2, 28),
      _d(2026, 3, 15),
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
    expect(policy.statementOf(early, _d(2026, 3, 1)).$3, _d(2026, 3, 20));
  });

  test('the last statement closed by a day, and the days before a change', () {
    expect(policy.closedBy(card, _d(2026, 4, 1)).$2, _d(2026, 3, 25));
    expect(policy.closedBy(card, _d(2026, 3, 25)).$2, _d(2026, 3, 25));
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
    expect(policy.billingDays(changed, close: _d(2026, 3, 5)), (
      closing: 5,
      due: 20,
    ));
    expect(policy.billingDays(changed, close: _d(2026, 5, 25)), (
      closing: 25,
      due: 10,
    ));
  });

  test('a purchase is billed once its statement has closed', () {
    final e = Entry(
      id: 'e',
      date: _d(2026, 3, 20),
      type: EntryType.expense,
      amount: 300,
      account: 'card',
    );
    expect(policy.billedPeriods(card, e, _d(2026, 3, 24)), 0);
    expect(policy.billedPeriods(card, e, _d(2026, 3, 25)), 1);
  });
}
