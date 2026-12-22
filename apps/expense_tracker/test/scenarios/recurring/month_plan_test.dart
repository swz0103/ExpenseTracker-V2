import 'package:expense_tracker/src/app/ledger_recurring.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:ledger_recurring/ledger_recurring.dart';
import 'package:flutter_test/flutter_test.dart';

/// 定期交易's month: each day with what falls due, matched to its
/// bookings, and what can be booked.
void main() {
  test('a month lays every active item on its days, booked or not', () {
    final ledger = demoLedger();
    final today = ledger.today;
    final plan = monthPlan(LedgerRecurring(ledger), today.year, today.month);
    final shown = [
      for (final list in plan.values)
        for (final d in list) d.item.id,
    ];
    for (final r in ledger.recurring.all) {
      final times = r.active ? r.datesIn(today.year, today.month).length : 0;
      expect(shown.where((id) => id == r.id).length, times, reason: r.name);
    }
    for (final list in plan.values) {
      for (final d in list) {
        final booked = [
          for (final e in ledger.entries.inMonth(today.year, today.month))
            if (e.recurring == d.item.id) e,
        ];
        if (d.booked != null) expect(booked, contains(d.booked));
      }
    }
  });

  test('its nearest day can be booked, and no day already done with', () {
    final ledger = demoLedger();
    final today = ledger.today;
    final plan = monthPlan(LedgerRecurring(ledger), today.year, today.month);
    final agenda = MonthAgenda(plan);
    final next = ledger.recurringService.nextDate;
    expect(agenda.offers(agenda.open.first, today, next: next), isTrue);
    for (final x in [...agenda.booked, ...agenda.skipped]) {
      expect(agenda.offers(x, today, next: next), isFalse);
    }
  });

  test('the next three times follow the item\'s rhythm', () {
    final ledger = demoLedger();
    final monthly = ledger.recurring.all.firstWhere((r) => r.every == 1);
    final next = nextTimes(monthly, ledger.today);
    expect(next, hasLength(3));
    expect(next[1].isAfter(next[0]) && next[2].isAfter(next[1]), isTrue);
  });
}
