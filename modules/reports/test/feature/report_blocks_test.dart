import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/feature/report_blocks.dart' show CategoryBlock;
import 'package:ledger_reports/model/report_reads.dart';

import '../support/fake_reads.dart';

/// Review 47 3: a category block is read with what was spent and how it
/// compares with last year, not only its share.
void main() {
  Future<void> show(WidgetTester tester, {int? change}) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 160,
          height: 120,
          child: CategoryBlock(
            book: bookOf(FakeReads(const [], today: DateTime.utc(2026))),
            category: const ReportCategory('飲食', 'food', 0xFF5C9A83),
            amount: 8800,
            share: 40,
            change: change,
            large: true,
            onTap: () {},
          ),
        ),
      ),
    ),
  );

  testWidgets('its amount and the change against last year are read', (
    tester,
  ) async {
    await show(tester, change: 5);
    expect(
      find.bySemanticsLabel('飲食 40%，支出 8,800 元，較去年同期多 5%'),
      findsOneWidget,
    );
    await show(tester, change: -12);
    expect(
      find.bySemanticsLabel('飲食 40%，支出 8,800 元，較去年同期少 12%'),
      findsOneWidget,
    );
    await show(tester);
    expect(find.bySemanticsLabel('飲食 40%，支出 8,800 元'), findsOneWidget);
  });
}
