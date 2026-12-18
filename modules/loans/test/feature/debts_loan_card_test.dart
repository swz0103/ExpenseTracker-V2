import 'package:design/display/shown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:ledger_loans/src/feature/debts_loan_card.dart';
import 'package:shell/book.dart';

import '../support/fake_book.dart';

void main() {
  testWidgets('a loan\'s ring is read as 已還 N%, as the card says it', (
    tester,
  ) async {
    const loan = BookAccount(
      id: 'car',
      name: '車貸',
      kind: AccountKind.loan,
      currency: 'TWD',
      principal: 400000,
    );
    final b = FakeBook(accounts: const [loan], balances: {'car': -300000});
    var tapped = 0;
    await tester.pumpWidget(
      onPhone(
        DebtLoanCard(
          shown: const Shown(false),
          debts: b,
          loan: loan,
          onTap: () => tapped++,
        ),
      ),
    );
    final ring = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    // 400,000 borrowed, 300,000 owed: 100,000 / 400,000 = 25% paid.
    expect((ring.semanticsLabel, ring.semanticsValue), ('已還', '25%'));
    expect(
      find.bySemanticsLabel(RegExp('^車貸，原借 400,000，尚欠 300,000，已還 25%')),
      findsOneWidget,
    );
    await tester.tap(find.text('車貸'));
    expect(tapped, 1);
  });

  testWidgets('without its amount taken out, a mark and no ring', (
    tester,
  ) async {
    const loan = BookAccount(
      id: 'car',
      name: '車貸',
      kind: AccountKind.loan,
      currency: 'TWD',
    );
    final b = FakeBook(accounts: const [loan], balances: {'car': -5000});
    await tester.pumpWidget(
      onPhone(
        DebtLoanCard(
          shown: const Shown(true),
          debts: b,
          loan: loan,
          onTap: () {},
        ),
      ),
    );
    expect(find.byType(PaidRing), findsNothing);
    expect(find.text('••••'), findsOneWidget);
  });
}
