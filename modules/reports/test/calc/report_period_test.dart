import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/calc/report_period.dart';

void main() {
  final today = DateTime.utc(2026, 8, 17);

  test('each span holds today, with its title and stretches', () {
    final month = ReportPeriod.of(ReportSpan.month, today);
    expect(month.title, '2026 年 8 月');
    expect(month.from, DateTime.utc(2026, 8));
    expect(month.to, DateTime.utc(2026, 8, 31));
    expect(month.next, DateTime.utc(2026, 9));
    expect(
      [for (final s in month.stretches) s.$1],
      ['1 日', '8 日', '15 日', '22 日', '29 日'],
    );
    expect(month.stretches.last.$3, DateTime.utc(2026, 8, 31));

    final quarter = ReportPeriod.of(ReportSpan.quarter, today);
    expect(quarter.title, '2026 年 第 3 季');
    expect(quarter.months, 3);
    expect([for (final s in quarter.stretches) s.$1], ['7月', '8月', '9月']);

    final year = ReportPeriod.of(ReportSpan.year, today);
    expect(year.title, '2026 年');
    expect(year.stretches, hasLength(12));
    expect(year.stretches.first.$1, '1');

    final custom = ReportPeriod.of(ReportSpan.custom, today);
    expect(custom.months, 12);
    expect(custom.title, startsWith('2025/9 – '));
  });

  test('a range keeps its months, steps by its length and compares', () {
    final range = ReportPeriod.range(
      DateTime.utc(2026, 2, 14),
      DateTime.utc(2026, 4, 2),
    );
    expect(range.start, DateTime.utc(2026, 2));
    expect(range.months, 3);
    expect(range.step(-1).start, DateTime.utc(2025, 11));
    expect(range.step(1).end, DateTime.utc(2026, 7));
    expect(
      range,
      ReportPeriod.range(DateTime.utc(2026, 2), DateTime.utc(2026, 4)),
    );
    expect(
      range == ReportPeriod.range(DateTime.utc(2026, 2), DateTime.utc(2026, 5)),
      isFalse,
    );
    final a = ReportPeriod(
      ReportSpan.month,
      DateTime.utc(2026, 8),
      DateTime.utc(2026, 8),
    );
    final b = ReportPeriod(
      ReportSpan.month,
      DateTime.utc(2026, 8),
      DateTime.utc(2026, 9),
    );
    expect(a, b);
    expect(a.hashCode, b.hashCode);
  });
}
