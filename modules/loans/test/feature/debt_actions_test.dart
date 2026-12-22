import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/src/feature/debt_actions.dart';

import '../support/fake_book.dart';

void main() {
  testWidgets('side by side, each as wide as the next; one alone has the '
      'whole row', (tester) async {
    double width(int i) => tester.getSize(find.byKey(ValueKey(i))).width;
    Widget action(int i) => SizedBox(key: ValueKey(i), height: 48);
    await tester.pumpWidget(onPhone(DebtActions([action(0), action(1)])));
    expect(width(0), width(1));
    final whole = tester.getSize(find.byType(DebtActions)).width;
    expect(width(0) + width(1), lessThan(whole));
    await tester.pumpWidget(onPhone(DebtActions([action(0)])));
    expect(width(0), whole);
  });
}
