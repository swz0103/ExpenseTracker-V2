import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/credit_cards.dart' show CardSchedule;
import 'package:ledger_accounts/billing.dart';
import 'package:ledger_accounts/model/account.dart';
import 'package:ledger_entries/model.dart' show Entry;

/// A policy that bills a card by its own days, as the app's does: the
/// card's [Account.closingDay], [Account.dueDay] and [Account.history]
/// read as domain's [CardSchedule]. Moved closes and instalments are the
/// app's (`ScheduleBilling`, tested with the app's cards).
final class ByOwnDays implements BillingPolicy {
  const ByOwnDays();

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

/// [year]-[month]-[day] as the policy's days are: a UTC midnight.
DateTime utcDay(int year, int month, int day) => DateTime.utc(year, month, day);
