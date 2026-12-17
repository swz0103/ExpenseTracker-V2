import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_reports/src/calc/period_tally.dart';

import '../support/fake_source.dart';

void main() {
  final today = DateTime.utc(2026, 9, 10);

  test('a tally sums what counts today and lists the 預定 apart', () {
    final t = PeriodTally.of([
      earn(DateTime.utc(2026, 9, 1), 900),
      spend(DateTime.utc(2026, 9, 1), 100, '餐飲', merchant: 'A', tags: ['x']),
      spend(DateTime.utc(2026, 9, 2), 300, '餐飲', merchant: 'B'),
      spend(DateTime.utc(2026, 9, 2), 300, '交通', merchant: 'A'),
      Entry(
        id: 'div',
        date: DateTime.utc(2026, 9, 3),
        type: EntryType.dividend,
        amount: 50,
        account: 'broker',
      ),
      spend(DateTime.utc(2026, 9, 20), 70, '餐飲'),
    ], today);
    expect(t.income, 900 + t.dividends);
    expect(t.expense, 700);
    expect(t.count, 5);
    expect(t.days, 3);
    // The first of two as large.
    expect(t.biggest!.category, '餐飲');
    expect(t.biggest!.amount, 300);
    expect(t.spending, {'餐飲': 400, '交通': 300});
    expect(t.merchants, [('A', 2, 400), ('B', 1, 300)]);
    expect(t.tags, [('x', 100)]);
    expect(t.planned.single.amount, 70);
    expect(t.weekdays.fold(0, (s, x) => s + x), 700);
  });

  test('tallies of stretches that do not overlap add up', () {
    final a = PeriodTally.of([
      spend(DateTime.utc(2026, 8, 1), 500, '餐飲', merchant: 'A', tags: ['x']),
      spend(DateTime.utc(2026, 8, 30), 70, '餐飲'),
    ], DateTime.utc(2026, 8, 10));
    final b = PeriodTally.of([
      earn(DateTime.utc(2026, 9, 1), 900),
      spend(DateTime.utc(2026, 9, 2), 200, '餐飲', merchant: 'A', tags: ['x']),
      spend(DateTime.utc(2026, 9, 3), 800, '交通'),
    ], today);
    final t = PeriodTally.sum([a, b, PeriodTally.of(const [], today)]);
    expect(t.income, 900);
    expect(t.expense, 1500);
    expect(t.count, 4);
    expect(t.days, 4);
    expect(t.biggest!.amount, 800);
    expect(t.spending, {'餐飲': 700, '交通': 800});
    expect(t.merchants, [('A', 2, 700)]);
    expect(t.tags, [('x', 700)]);
    expect(t.planned, hasLength(1));
  });

  test('a tally handed out cannot be changed: the app keeps it for the '
      'next report (R107-1)', () {
    final month = PeriodTally.of([
      spend(DateTime.utc(2026, 9, 1), 100, '餐飲'),
      spend(DateTime.utc(2026, 9, 20), 70, '餐飲'),
    ], today);
    for (final t in [
      month,
      PeriodTally.sum([month, month]),
    ]) {
      expect(() => t.spending['餐飲'] = 0, throwsUnsupportedError);
      expect(() => t.spending.clear(), throwsUnsupportedError);
      expect(() => t.weekdays[0] = 1, throwsUnsupportedError);
      expect(() => t.planned.clear(), throwsUnsupportedError);
    }
    // Summing reads the parts, never changes them.
    expect(month.spending, {'餐飲': 100});
    expect(month.planned, hasLength(1));
    expect(PeriodTally.sum([month, month]).expense, 200);
    expect(month.expense, 100);
  });
}
