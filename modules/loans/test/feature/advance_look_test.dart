import 'package:design/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/calc/advance.dart';
import 'package:ledger_loans/feature/advance_look.dart';

void main() {
  test('a sum paid for someone: 未收回, 部分收回 or 已結清', () {
    expect(advanceLook(AdvanceStatus.open).words, '未收回');
    expect(advanceLook(AdvanceStatus.partlySettled).words, '部分收回');
    expect(advanceLook(AdvanceStatus.settled).words, '已結清');
    expect(advanceLook(AdvanceStatus.settled).color, AppColors.positive);
    expect(advanceLook(AdvanceStatus.partlySettled).id, 'partlySettled');
  });
}
