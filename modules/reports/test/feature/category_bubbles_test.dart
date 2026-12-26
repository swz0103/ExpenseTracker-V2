import 'package:design/charts/bubble_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/calc/report_period.dart';
import 'package:ledger_reports/src/feature/category_bubbles.dart';
import 'package:ledger_reports/src/feature/reports.dart';

import '../support/fake_reads.dart';
import '../support/fake_source.dart';

/// 報表 › 分類's bubbles: the largest categories each in one of their own,
/// the rest together.
void main() {
  final today = DateTime.utc(2026, 10, 15);

  Future<List<String>> show(
    WidgetTester tester,
    Map<String, int> spent, {
    int lastYear = 0,
  }) async {
    final reads = FakeReads([
      for (final MapEntry(:key, :value) in spent.entries)
        spend(DateTime.utc(2026, 10, 3), value, key),
      if (lastYear > 0) spend(DateTime.utc(2025, 10, 3), lastYear, '飲食'),
    ], today: today);
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: CategoryBubbles(
                  book: bookOf(reads),
                  report: reportOf(
                    reads,
                    ReportPeriod(
                      ReportSpan.year,
                      DateTime.utc(2026),
                      DateTime.utc(2026),
                    ),
                    today,
                  ),
                  onCategory: opened.add,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return opened;
  }

  List<CategoryBubble> bubbles(WidgetTester tester) => [
    ...tester.widgetList<CategoryBubble>(find.byType(CategoryBubble)),
  ];

  test('how much more or less than a year before, null with nothing then', () {
    expect(CategoryBubbles.changeOn(150, 100), 50);
    expect(CategoryBubbles.changeOn(50, 100), -50);
    expect(CategoryBubbles.changeOn(50, 0), isNull);
    expect(CategoryBubbles.changeOn(50, null), isNull);
  });

  testWidgets('each category is as large as what it spent, and a tap on it '
      'opens it', (tester) async {
    final opened = await show(tester, {'飲食': 6000, '交通': 3000, '娛樂': 1000});
    final shown = bubbles(tester);
    expect([for (final b in shown) b.share], [60, 30, 10]);
    expect(shown[0].radius, greaterThan(shown[1].radius));
    expect(shown[1].radius, greaterThan(shown[2].radius));
    await tester.tap(find.byType(CategoryBubble).first);
    await tester.pumpAndSettle();
    expect(opened, ['飲食']);
  });

  testWidgets('past eight, the rest are one bubble that opens nothing', (
    tester,
  ) async {
    final opened = await show(tester, {
      for (var i = 0; i < 10; i++) '分類$i': 1000 - i * 50,
    });
    final shown = bubbles(tester);
    expect(shown, hasLength(8));
    await tester.tap(find.byType(CategoryBubble).last);
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
  });

  testWidgets('a screen reader hears each one: its name, share, amount and '
      'how it compares', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, {'飲食': 750, '交通': 250}, lastYear: 500);
    final chart = tester.widget<BubbleChart>(find.byType(BubbleChart));
    expect(chart.bubbles.first.label, '飲食 75%');
    expect(chart.bubbles.first.spoken, contains('較去年同期多 50%'));
    expect(find.bySemanticsLabel(RegExp('飲食 75%')), findsWidgets);
    handle.dispose();
  });

  testWidgets('a long name in a bubble too small for it is left to the row '
      'below', (tester) async {
    await show(tester, {'飲食': 9000, '家庭醫療保健與保險費用': 900});
    expect(find.text('飲食'), findsOneWidget);
    expect(find.text('家庭醫療保健與保險費用'), findsNothing);
    expect(find.text('9%'), findsOneWidget);
  });
}
