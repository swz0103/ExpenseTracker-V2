import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/calc/report.dart';
import 'package:ledger_reports/src/calc/report_period.dart';

import '../support/fake_source.dart';

DateTime d(int m, int day, [int y = 2026]) => DateTime.utc(y, m, day);

void main() {
  // Today is 17 September 2026; one 預定 entry is dated after it.
  final today = d(9, 17);
  final book = FakeSource(
    [
      earn(d(9, 1), 50000),
      spend(d(9, 2), 300, '早餐', merchant: '早餐店', tags: ['上班']),
      spend(d(9, 3), 1200, '餐飲', merchant: '早餐店'),
      spend(d(9, 9), 800, '交通', merchant: '捷運'),
      spend(d(9, 9), 90, '其他'),
      refund(d(9, 10), 500, '服飾'),
      spend(d(9, 25), 4000, '房租'),
      spend(d(9, 5, 2025), 700, '餐飲'),
      spend(d(8, 20), 2000, '交通'),
    ],
    today: today,
    parents: {'早餐': '餐飲'},
  );
  final september = ReportPeriod.of(ReportSpan.month, today);
  Report of(ReportPeriod p) => Report.of(p, source: book, today: today);

  test('a month: sums, stretches, last year and the blocks', () {
    final r = of(september);
    expect(r.today, today);
    expect(r.income, 50000);
    // 300 + 1200 + 800 + 90 - 500, the 預定 rent apart.
    expect(r.expense, 1890);
    expect(r.dividends, 0);
    expect(r.lastExpense, 700);
    expect(r.stretches, hasLength(5));
    expect([for (final b in r.buckets) b.expense], [1500, 390, 0, 0, 0]);
    expect(
      [for (final b in r.buckets) b.ahead],
      [false, false, false, true, true],
    );
    expect(r.peak, 0);
    // Per seven days over the 17 days counted: 1890 * 7 / 17, rounded.
    expect(r.perStretch, 778);
    expect(r.worthBefore, -2700);
    expect(r.worthNow, 50000 - 2700 - 1890);
    expect(r.worth.last, isNull);
    // 早餐 counts under 餐飲 (D54).
    expect(r.spending['餐飲'], 1500);
    expect(r.lastSpending['餐飲'], 700);
    expect(r.names, ['餐飲', '交通', '其他']);
    expect(r.refunded, ['服飾']);
    expect(r.spentOnBlocks, 2390);
    expect(r.largest, 1500);
    expect(r.merchants.first, ('早餐店', 2, 1500));
    expect(r.tags, [('上班', 300)]);
    expect(r.count, 6);
    expect(r.days, 5);
    expect(r.biggestSpend!.amount, 1200);
    expect(r.weekdays.fold(0, (s, x) => s + x), 1890);
    expect(r.planned.single.amount, 4000);
    expect(r.plannedSpending, 4000);
    final blocks = r.blocks(1);
    expect((blocks.first as CategoryShare).name, '餐飲');
    expect((blocks.first as CategoryShare).last, 700);
    expect(blocks.first.amount, 1500);
    expect((blocks.last as RestShare).names, ['交通', '其他']);
    expect(blocks.last.amount, 890);
    expect(r.blocks(5), hasLength(3));
  });

  test('a period that spent nothing has no dearest stretch (UX-04)', () {
    // June 2026: no entry at all, so no month is 支出最高 at 0.
    final quiet = of(ReportPeriod.of(ReportSpan.month, d(6, 10)));
    expect(
      [for (final b in quiet.buckets) b.expense].every((e) => e == 0),
      isTrue,
    );
    expect(quiet.peak, isNull);
  });

  test('a longer period averages whole months only', () {
    final quarter = of(ReportPeriod.of(ReportSpan.quarter, today));
    // July and August are over: (0 + 2000) / 2.
    expect(quarter.perStretch, 1000);
    // September, under way, is left out, and the page names it so.
    expect(quarter.leavesOutRunning, isTrue);
    expect(quarter.peak, 1);
    final ahead = of(ReportPeriod.of(ReportSpan.year, d(1, 1, 2027)));
    expect(ahead.peak, isNull);
    expect(ahead.perStretch, 0);
    expect(ahead.leavesOutRunning, isFalse);
    expect(ahead.worth.every((w) => w == null), isTrue);
    // The month under way while none is over: what it spent so far.
    final first = of(ReportPeriod(ReportSpan.custom, d(9, 1), d(10, 1)));
    expect(first.perStretch, 1890);
    expect(first.leavesOutRunning, isFalse);
    expect(
      Report.of(
        ReportPeriod.of(ReportSpan.month, d(10, 1)),
        source: book,
        today: today,
      ).perStretch,
      0,
    );
  });

  test('the entries of a period, and those spent under a category', () {
    final between = Report.entriesBetween(book, d(9, 2), d(9, 9));
    expect(between, hasLength(4));
    final (under, total) = Report.spentUnder('餐飲', book, september, today);
    expect([for (final e in under) e.amount], [1200, 300]);
    expect(total, 1500);
  });
}
