import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/src/calc/period_status.dart';
import 'package:ledger_recurring/src/feature/period_look.dart';

void main() {
  test('each period says where it stands, with a stable id', () {
    expect(
      [for (final s in RecurringPeriodStatus.values) recurringLook(s).words],
      ['未到期', '到期', '已入帳', '已略過', '已暫停'],
    );
    expect(
      [for (final s in RecurringPeriodStatus.values) recurringLook(s).id],
      ['upcoming', 'due', 'booked', 'skipped', 'paused'],
    );
  });

  test('a day all let go is 已略過, not 已入帳 (F84)', () {
    expect(settledDayWords([RecurringPeriodStatus.skipped]), '已略過');
    expect(settledDayWords([RecurringPeriodStatus.booked]), '已入帳');
    expect(
      settledDayWords([
        RecurringPeriodStatus.booked,
        RecurringPeriodStatus.skipped,
      ]),
      '已入帳 · 已略過',
    );
  });
}
