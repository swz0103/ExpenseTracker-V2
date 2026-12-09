import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/feature/report_blocks.dart' show CategoryBlock;
import 'package:ledger_reports/model/report_reads.dart';

import '../support/fake_reads.dart';

/// Review 47 3: a category block is read with what was spent and how it
/// compares with last year, not only its share.
void main() {
  Future<void> show(WidgetTester tester, {int? change, double width = 160}) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: width,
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

  // R111-4: on a narrow block a change of millions of per cent, as a
  // large book has against a small last year, does not fit beside the
  // icon: it goes under it, whole, and nothing overflows.
  testWidgets('a wide change goes under the icon on a narrow block', (
    tester,
  ) async {
    await show(tester, change: 3824517, width: 96);
    expect(tester.takeException(), isNull);
    final change = tester.getRect(find.text('▲ 3824517%'));
    final icon = tester.getRect(
      find.byWidgetPredicate((w) => w.runtimeType.toString() == 'SquareIcon'),
    );
    expect(change.top, greaterThanOrEqualTo(icon.bottom));
    expect(change.right, lessThanOrEqualTo(96));
    // Beside it while it fits.
    await show(tester, change: 5);
    expect(
      tester.getRect(find.text('▲ 5%')).top,
      lessThan(
        tester
            .getRect(
              find.byWidgetPredicate(
                (w) => w.runtimeType.toString() == 'SquareIcon',
              ),
            )
            .bottom,
      ),
    );
  });
}
