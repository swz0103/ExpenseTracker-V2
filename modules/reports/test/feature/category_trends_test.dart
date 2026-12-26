import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_reports/src/calc/report.dart';
import 'package:ledger_reports/src/calc/report_period.dart';
import 'package:ledger_reports/src/feature/category_bubbles.dart';
import 'package:ledger_reports/src/feature/category_trends.dart';
import 'package:ledger_reports/src/feature/reports.dart';

import '../support/fake_reads.dart';
import '../support/fake_source.dart';

void main() {
  final today = DateTime.utc(2026, 10, 15);

  /// 飲食 1,000 in 8 月 and 400 in 10 月 against 700 a year before; 交通 90
  /// in 9 月, nothing the year before; [last] leaves the year before out.
  List<Entry> entries({bool last = true}) => [
    spend(DateTime.utc(2026, 8, 3), 1000, '飲食'),
    spend(DateTime.utc(2026, 10, 3), 400, '飲食'),
    spend(DateTime.utc(2026, 9, 3), 90, '交通'),
    spend(DateTime.utc(2026, 10, 30), 5000, '交通'),
    if (last) spend(DateTime.utc(2025, 8, 3), 700, '飲食'),
  ];
  FakeReads reads({bool last = true, bool hidden = false}) => FakeReads(
    entries(last: last),
    today: today,
    hidden: hidden,
  );
  Report year(FakeReads of) => reportOf(
    of,
    ReportPeriod(ReportSpan.year, DateTime.utc(2026), DateTime.utc(2026)),
    today,
  );

  test('what a category spent in each stretch, the one under way, and the '
      'one that spent the most more', () {
    final report = year(reads());
    expect(report.spentBy('飲食'), [0, 0, 0, 0, 0, 0, 0, 1000, 0, 400, 0, 0]);
    // One of 預定 is in none until its day (D25).
    expect(report.spentBy('交通'), [0, 0, 0, 0, 0, 0, 0, 0, 90, 0, 0, 0]);
    expect(report.runningStretch, 9);
    expect(report.mostMore, ('飲食', 700));
    // Nothing of a year before: nothing to compare with.
    expect(year(reads(last: false)).mostMore, isNull);
    final gone = reportOf(
      reads(),
      ReportPeriod(ReportSpan.year, DateTime.utc(2025), DateTime.utc(2025)),
      today,
    );
    expect(gone.runningStretch, isNull);
    // Nothing the year before that.
    expect(gone.mostMore, isNull);
  });

  Future<List<String>> show(WidgetTester tester, FakeReads of) async {
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CategoryTrends(
              book: bookOf(of),
              report: year(of),
              byMonth: true,
              onCategory: opened.add,
            ),
          ),
        ),
      ),
    );
    return opened;
  }

  testWidgets('each category with its bars, what it spent and the change; a '
      'tap opens it', (tester) async {
    final opened = await show(tester, reads());
    expect(find.text('比去年多最多'), findsOneWidget);
    expect(find.text('▲ 700'), findsOneWidget);
    expect(find.text('每個月的走勢'), findsOneWidget);
    expect(find.text('1,400'), findsOneWidget);
    expect(find.text('▲100%'), findsOneWidget);
    // Nothing a year before: no change to tell.
    expect(find.text('90'), findsOneWidget);
    expect(find.textContaining('%'), findsOneWidget);
    final food = tester.getSemantics(find.bySemanticsLabel('飲食').last);
    expect(food.value, '支出 1,400 元，較去年同期多 100%');
    await tester.tap(find.text('交通'));
    expect(opened, ['交通']);
  });

  testWidgets('hidden amounts are dots here too', (tester) async {
    await show(tester, reads(hidden: true));
    expect(find.text('1,400'), findsNothing);
    expect(find.textContaining('700'), findsNothing);
  });

  test('the bars: the one under way in its own colour, a stub for none', () {
    final drawn = <(Rect, Color)>[];
    const TrendBars(
      [10, 0, 5],
      now: 2,
      color: Color(0xFF000001),
      past: Color(0xFF000002),
      ahead: Color(0xFF000003),
    ).paint(_Canvas(drawn), const Size(30, 20));
    expect([for (final (_, color) in drawn) color.toARGB32() & 0xF], [2, 3, 1]);
    expect([for (final (bar, _) in drawn) bar.height], [20, 3, 10]);
    expect([for (final (bar, _) in drawn) bar.bottom], [20, 20, 20]);
  });

  test('the bars are drawn again only for others', () {
    TrendBars bars(List<int> amounts, {int? now}) => TrendBars(
      amounts,
      now: now,
      color: const Color(0xFF000001),
      past: const Color(0xFF000002),
      ahead: const Color(0xFF000003),
    );
    expect(bars([1, 2]).shouldRepaint(bars([1, 2])), isFalse);
    expect(bars([1, 2]).shouldRepaint(bars([1, 3])), isTrue);
    expect(bars([1, 2]).shouldRepaint(bars([1])), isTrue);
    expect(bars([1, 2], now: 1).shouldRepaint(bars([1, 2])), isTrue);
  });

  test('a change is of what was spent before; none of nothing', () {
    expect(CategoryBubbles.changeOn(150, 100), 50);
    expect(CategoryBubbles.changeOn(150, 0), isNull);
    expect(CategoryBubbles.changeOn(150, null), isNull);
  });
}

class _Canvas implements Canvas {
  _Canvas(this.drawn);

  final List<(Rect, Color)> drawn;

  @override
  void drawRRect(RRect rrect, Paint paint) =>
      drawn.add((rrect.outerRect, paint.color));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
