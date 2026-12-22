import 'package:design/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart' show Entry, TransferDrafts;
import 'package:ledger_loans/src/calc/advance.dart';
import 'package:ledger_loans/src/feature/advance_look.dart';

void main() {
  test('a sum paid for someone: 未收回, 部分收回 or 已結清', () {
    expect(advanceLook(AdvanceStatus.open).words, '未收回');
    expect(advanceLook(AdvanceStatus.partlySettled).words, '部分收回');
    expect(advanceLook(AdvanceStatus.settled).words, '已結清');
    expect(advanceLook(AdvanceStatus.settled).color, AppColors.positive);
    expect(advanceLook(AdvanceStatus.partlySettled).id, 'partlySettled');
  });

  test("the oldest sum's age: in days, today, from the start (R136-2) or "
      'none for a day ahead (R136-6)', () {
    final today = DateTime.utc(2026, 12, 10);
    Entry lent(DateTime day) =>
        TransferDrafts.between(date: day, from: 'bank', to: 'amy');
    expect(oldestAge(today, lent(DateTime.utc(2026, 12, 7))), '最久 3 天');
    expect(oldestAge(today, lent(today)), '今天借出');
    expect(oldestAge(today, lent(DateTime.utc(2026, 12, 11))), isNull);
    // Dated today for its order only: no day is known.
    final opening = TransferDrafts.openingOwed('amy', date: today, amount: 500);
    expect(oldestAge(today, opening), '期初就欠');
  });

  test('the one lent first of many: by its day, but what was owed from the '
      'start before any', () {
    Entry lent(String id, DateTime day) =>
        TransferDrafts.between(id: id, date: day, from: 'bank', to: 'amy');
    final june = lent('june', DateTime.utc(2026, 6, 1));
    final may = lent('may', DateTime.utc(2026, 5, 1));
    // Dated later than either, for its order in one person's list only.
    final opening = TransferDrafts.openingOwed(
      'ben',
      date: DateTime.utc(2026, 7, 1),
      amount: 500,
    );
    expect(oldestOwed([june, may])?.id, 'may');
    expect(oldestOwed([june, opening, may]), same(opening));
    expect(oldestOwed(const []), isNull);
  });
}
