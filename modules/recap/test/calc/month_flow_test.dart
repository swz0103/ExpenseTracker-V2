import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_recap/src/calc/month_flow.dart';

import '../support/fake_reads.dart';

void main() {
  MonthFlow flow(
    List<Entry> entries, [
    Map<String, String> parents = const {},
  ]) => MonthFlow.of(entries, today, parentOf: (name) => parents[name]);

  test('what came in, what was spent, and what is left of it', () {
    final month = flow([
      earned(1000),
      spent(3, 200),
      spent(3, 50),
      spent(9, 5),
    ]);
    expect((month.income, month.expense, month.left), (1000, 255, 745));
    expect(month.kept, 0.745);
    expect(month.days, {1, 3, 9});
  });

  test('more spent than came in keeps nothing; no income has no share', () {
    expect(flow([earned(100), spent(3, 300)]).kept, 0);
    expect(flow([earned(100), spent(3, 300)]).left, -200);
    expect(flow([spent(3, 300)]).kept, isNull);
  });

  test('a category under another counts with the one at the top, the most '
      'first and a tie by name', () {
    final month = flow(
      [
        spent(1, 60, category: '早餐'),
        spent(2, 50, category: '飲食'),
        spent(3, 90, category: '交通'),
        spent(4, 90, category: '乙'),
      ],
      const {'早餐': '飲食'},
    );
    expect(month.byCategory, {'飲食': 110, '交通': 90, '乙': 90});
    expect(month.largest, [('飲食', 110), ('乙', 90), ('交通', 90)]);
  });

  test('what is dated after today counts in none of it', () {
    final month = flow([spent(3, 10), spent(3, 500, month: 10)]);
    expect((month.entries.length, month.expense), (1, 10));
  });
}
