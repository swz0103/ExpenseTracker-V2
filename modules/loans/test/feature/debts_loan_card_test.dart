import 'package:design/display/shown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:ledger_loans/src/feature/debts_loan_card.dart';
import 'package:ledger_loans/src/feature/loan_reading.dart';
import 'package:shell/book.dart';

import '../support/fake_book.dart';

void main() {
  final today = DateTime.utc(2026, 10, 4);

  Widget card(
    BookAccount loan, {
    required int owed,
    double? share,
    bool hidden = false,
    VoidCallback? onTap,
  }) => onPhone(
    DebtLoanCard(
      shown: Shown(hidden),
      share: share,
      reading: LoanReading(loan, owed: owed, today: today),
      onTap: onTap ?? () {},
    ),
  );

  testWidgets('a loan\'s bar is read as 已還 N%, as the card says it', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    const loan = BookAccount(
      id: 'car',
      name: '車貸',
      kind: AccountKind.loan,
      currency: 'TWD',
      principal: 400000,
    );
    var tapped = 0;
    await tester.pumpWidget(
      card(loan, owed: 300000, share: 0.25, onTap: () => tapped++),
    );
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    // 400,000 borrowed, 300,000 owed: 100,000 / 400,000 = 25% paid.
    expect(bar.value, 0.25);
    expect((bar.semanticsLabel, bar.semanticsValue), ('已還', '25%'));
    expect(find.text('尚欠 300,000'), findsOneWidget);
    // No terms to say a month's payment by: what was borrowed.
    expect(find.text('原借 400,000'), findsOneWidget);
    expect(find.text('已還 25%'), findsOneWidget);
    expect(
      find.bySemanticsLabel('車貸，尚欠 300,000 元，原借 400,000 元，已還 25%'),
      findsOneWidget,
    );
    await tester.tap(find.text('車貸'));
    expect(tapped, 1);
    semantics.dispose();
  });

  testWidgets('with its terms, the month\'s payment, the periods paid and '
      'the next one', (tester) async {
    final semantics = tester.ensureSemantics();
    final loan = BookAccount(
      id: 'car',
      name: '車貸',
      kind: AccountKind.loan,
      currency: 'TWD',
      principal: 120000,
      rate: 0,
      months: 12,
      repay: 'even',
      start: DateTime.utc(2026, 5, 15),
      paidPeriods: 5,
      paidAsOf: DateTime.utc(2026, 10, 1),
    );
    await tester.pumpWidget(card(loan, owed: 70000, share: 50 / 120));
    // 120,000 at no interest over 12 months: 10,000 a month; five paid by
    // September's, so 15 October's is next.
    expect(find.text('本息平均 · 每月約 10,000'), findsOneWidget);
    expect(find.text('已繳 5／12 期'), findsOneWidget);
    expect(find.text('下次 10/15 · 10,000'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        '車貸，尚欠 70,000 元，本息平均 · 每月約 10,000 元，已還 42%，'
        '已繳 5／12 期，下次 10/15 · 10,000 元',
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('without its amount taken out, no bar and no share; amounts '
      'hidden are dots', (tester) async {
    const loan = BookAccount(
      id: 'car',
      name: '車貸',
      kind: AccountKind.loan,
      currency: 'TWD',
    );
    await tester.pumpWidget(card(loan, owed: 5000, hidden: true));
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('尚欠 ••••'), findsOneWidget);
    expect(find.textContaining('已還'), findsNothing);
  });

  testWidgets('a long name has the whole line, what is left under it', (
    tester,
  ) async {
    const loan = BookAccount(
      id: 'house',
      name: '新北市新莊區的自住房屋貸款',
      kind: AccountKind.loan,
      currency: 'TWD',
    );
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(card(loan, owed: 12500000));
    final name = tester.getRect(find.text(loan.name));
    final left = tester.getRect(find.text('尚欠 12,500,000'));
    expect(left.top, greaterThanOrEqualTo(name.bottom));
    expect(tester.takeException(), isNull);
  });
}
