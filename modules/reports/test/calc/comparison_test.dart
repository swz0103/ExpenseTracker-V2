import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/calc/comparison.dart';

import '../support/fake_source.dart';

void main() {
  final book = FakeSource(
    [
      earn(DateTime.utc(2026, 9, 1), 3000),
      spend(DateTime.utc(2026, 9, 2), 300, '早餐'),
      spend(DateTime.utc(2026, 9, 3), 100, '交通'),
      earn(DateTime.utc(2026, 10, 1), 2000),
      spend(DateTime.utc(2026, 10, 2), 900, '交通'),
    ],
    today: DateTime.utc(2026, 10, 31),
    parents: {'早餐': '餐飲'},
  );

  test('two periods side by side, the largest difference first', () {
    final september = sumsBetween(
      book,
      DateTime.utc(2026, 9, 1),
      DateTime.utc(2026, 9, 30),
    );
    final october = sumsBetween(
      book,
      DateTime.utc(2026, 10, 1),
      DateTime.utc(2026, 10, 31),
    );
    expect(september.byCategory, {'餐飲': 300, '交通': 100});
    expect(september.left, 2600);
    expect(compare(october, september), [
      ('收入', 2000, 3000),
      ('支出', 900, 400),
      ('結餘', 1100, 2600),
      ('交通', 900, 100),
      ('餐飲', 0, 300),
    ]);
  });

  test('a tie in the difference goes by name, whatever order the sums '
      'met the categories in (R93-3)', () {
    const a = PeriodSums(0, 300, {'餐飲': 100, '交通': 200});
    const b = PeriodSums(0, 300, {'交通': 300, '餐飲': 0});
    const c = PeriodSums(0, 300, {'交通': 200, '餐飲': 100});
    final rows = compare(a, b).skip(3).map((r) => r.$1);
    expect(rows, ['交通', '餐飲']);
    expect(compare(c, b), compare(a, b));
  });
}
