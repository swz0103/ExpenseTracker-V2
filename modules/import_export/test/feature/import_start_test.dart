import 'package:design/components/setting_card.dart' show AcrossCard;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_import_export/src/feature/import_start.dart';
import 'package:ledger_import_export/src/model/words.dart';

void main() {
  Future<void> show(
    WidgetTester tester, {
    bool invoices = false,
    VoidCallback? onPickFile,
    VoidCallback? onPaste,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ImportStart(
          invoices: invoices,
          color: Colors.indigo,
          onPaste: onPaste ?? () {},
          onPickFile: onPickFile,
        ),
      ),
    ),
  );

  testWidgets('a CSV is shown as a table, with what a file must have', (
    tester,
  ) async {
    var picked = 0, pasted = 0;
    await show(tester, onPickFile: () => picked++, onPaste: () => pasted++);
    expect(find.byType(SampleTable), findsOneWidget);
    for (final column in ['日期', '類型', '金額', '帳戶', '分類', '商家']) {
      expect(find.text(column), findsOneWidget);
    }
    expect(find.text('只有日期和金額必填'), findsOneWidget);
    await tester.tap(find.widgetWithText(AcrossCard, ImportPageWords.pickFile));
    await tester.tap(find.widgetWithText(AcrossCard, ImportPageWords.paste));
    expect((picked, pasted), (1, 1));
  });

  testWidgets('where no file can be picked, only 貼上 is offered', (
    tester,
  ) async {
    await show(tester);
    expect(find.byType(AcrossCard), findsOneWidget);
    expect(
      find.widgetWithText(AcrossCard, ImportPageWords.paste),
      findsOneWidget,
    );
  });

  testWidgets('e-invoices show their own lines, not the table of a CSV', (
    tester,
  ) async {
    await show(tester, invoices: true);
    expect(find.byType(SampleTable), findsNothing);
    expect(find.text(ImportPageWords.invoiceExample), findsOneWidget);
    expect(find.text(importInvoicesHint), findsOneWidget);
  });
}
