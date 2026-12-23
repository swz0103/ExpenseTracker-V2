import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/feature/invoice_rows.dart';
import 'package:ledger_lottery/src/feature/more_row.dart';

import '../support/screen.dart';

void main() {
  testWidgets('a win marks the digits that are the same, and is read whole', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final frame = FakeFrame();
    final scope = scopeOf(FakeBook(autumnEntries), frame);
    final win = scope.checkOf(autumn).wins.first;
    await onCard(tester, WinRow(scope: scope, win: win));
    final number = tester.widget<Text>(
      find.byWidgetPredicate((w) => w is Text && w.textSpan != null),
    );
    final span = number.textSpan! as TextSpan;
    expect(span.text, 'AA1018');
    final same = span.children!.single as TextSpan;
    expect((same.text, same.style?.color), ('6005', AppColors.negative));
    expect(
      find.bySemanticsLabel(RegExp('AA10186005，五獎，末 4 碼一樣')),
      findsOneWidget,
    );
    expect(find.text('1,000'), findsOneWidget);
    await tester.tap(find.byType(WinRow));
    expect(frame.asked, ['show AA10186005']);
    semantics.dispose();
  });

  testWidgets('a long list scrolls in its sheet', (tester) async {
    final scope = scopeOf(FakeBook(const []));
    final book = FakeBook([
      for (var i = 0; i < 80; i++)
        bought('ZZ${'$i'.padLeft(8, '5')}', day: 1 + i % 28),
    ]);
    await onCard(
      tester,
      MoreRow(
        label: '沒中的 80 張',
        builder: (_) =>
            InvoicesList(scope: scope, invoices: book.invoicesIn(autumn)),
      ),
    );
    await tester.tap(find.text('沒中的 80 張'));
    await tester.pumpAndSettle();
    final last = find.text(book.invoicesIn(autumn).last.number);
    expect(last, findsNothing);
    await tester.scrollUntilVisible(
      last,
      400,
      scrollable: find.byType(Scrollable).last,
    );
    expect(last, findsOneWidget);
  });
}
