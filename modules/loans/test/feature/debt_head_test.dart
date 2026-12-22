import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/src/feature/debt_head.dart';

import '../support/fake_book.dart';

void main() {
  testWidgets('the figure in the middle, in its colour, read in words, '
      'with a line under it or none', (tester) async {
    final semantics = tester.ensureSemantics();
    Widget head({String? note}) => onPhone(
      DebtHead(
        color: ToolColors.loans,
        mark: const Text('A'),
        label: '尚欠',
        value: '286,000',
        spoken: '286,000 元',
        ink: AppColors.negative,
        note: note,
        noteSpoken: note == null ? null : '$note 元',
      ),
    );
    await tester.pumpWidget(head(note: '每月約 7,099'));
    expect(
      tester.widget<Text>(find.text('286,000')).style!.color,
      AppColors.negative,
    );
    final page = tester.getRect(find.byType(DebtHead));
    final figure = tester.getRect(find.text('286,000'));
    expect(figure.center.dx, moreOrLessEquals(page.center.dx, epsilon: 1));
    expect(find.bySemanticsLabel(RegExp('286,000 元')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('每月約 7,099 元')), findsOneWidget);
    // The mark is only the name's letter: not read.
    expect(find.bySemanticsLabel(RegExp('A')), findsNothing);
    await tester.pumpWidget(head());
    expect(find.textContaining('每月約'), findsNothing);
    semantics.dispose();
  });
}
