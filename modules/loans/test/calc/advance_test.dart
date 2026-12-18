import 'package:ledger_loans/src/calc/advance.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('advanceStatus', () {
    test('nothing back is open', () {
      expect(advanceStatus(amount: 500, left: 500), AdvanceStatus.open);
    });

    test('some back is partly settled', () {
      // 500 lent, 499 still owed: 1 came back.
      expect(
        advanceStatus(amount: 500, left: 499),
        AdvanceStatus.partlySettled,
      );
    });

    test('all back is settled', () {
      expect(advanceStatus(amount: 500, left: 0), AdvanceStatus.settled);
    });
  });

  test('days waited: 0 on the day itself', () {
    final today = DateTime.utc(2026, 10, 4);
    // 4 October - 1 October = 3 days.
    expect(daysSince(today, DateTime.utc(2026, 10, 1)), 3);
    expect(daysSince(today, today), 0);
  });

  // R136-6: a day ahead once came out 0, and its sum said 今天借出. It
  // has not waited at all: no age, as a sum with no known day.
  test('days waited: none for a sum dated ahead, not 0', () {
    final today = DateTime.utc(2026, 10, 4);
    expect(daysSince(today, DateTime.utc(2026, 10, 5)), isNull);
    expect(daysSince(today, DateTime.utc(2026, 10, 9)), isNull);
  });
}
