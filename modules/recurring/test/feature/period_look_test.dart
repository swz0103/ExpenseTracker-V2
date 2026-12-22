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
}
