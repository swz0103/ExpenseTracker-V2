import 'package:domain/investments.dart';
import 'package:domain/src/investments/taiwan_splits.dart'
    show taiwanParChangeTable, taiwanSplitTable;
import 'package:test/test.dart';

void main() {
  // The close before and the reference price after, as the exchange's list
  // has them.
  const prices = {
    '00676R': (2.04, 12.23),
    '00663L': (170.15, 24.30),
    '0050': (188.65, 47.16),
    '00673R': (7.02, 28.08),
    '00706L': (5.54, 22.16),
    '0052': (245.30, 35.04),
    '00715L': (10.43, 20.86),
    '00631L': (443.15, 20.14),
    '00674R': (5.18, 25.90),
    '00685L': (306.00, 12.75),
    '00662': (117.80, 23.56),
    '0053': (214.75, 26.84),
  };
  const parPrices = {
    '5314': (1390.00, 69.50),
    '8932': (199.50, 99.75),
    '8937': (145.50, 36.38),
    '3086': (325.00, 32.50),
    '5904': (720.00, 72.00),
    '4747': (56.50, 28.25),
    '6870': (531.00, 132.75),
  };

  test('each ratio is that of the prices before and after', () {
    for (final (table, listed) in [
      (taiwanSplitTable, prices),
      (taiwanParChangeTable, parPrices),
    ]) {
      final rows = table.trim().split('\n');
      expect({
        for (final row in rows) row.split(',').first,
      }, listed.keys.toSet());
    }
    for (final MapEntry(key: code, value: (before, after)) in {
      ...prices,
      ...parPrices,
    }.entries) {
      final [split] = taiwanSplitsOf(code, until: DateTime.utc(2026, 12, 31));
      expect(split.parChange, parPrices.containsKey(code), reason: code);
      expect(
        before / after * split.from / split.to,
        closeTo(1, .005),
        reason: code,
      );
      expect(split.from == 1 || split.to == 1, isTrue, reason: code);
      expect(split.day.weekday, lessThan(6), reason: code);
    }
  });

  test('a split counts from the day it trades again', () {
    expect(taiwanSplitsOf('0050', until: DateTime.utc(2025, 6, 17)), isEmpty);
    final [split] = taiwanSplitsOf('0050', until: DateTime.utc(2025, 6, 18));
    expect(split.after(1001), 4004);
    expect(taiwanSplitsOf('2330', until: DateTime.utc(2026, 12, 31)), isEmpty);
  });

  test('the part of a share is not kept', () {
    final [split] = taiwanSplitsOf('00676R', until: DateTime.utc(2025, 2, 19));
    expect(split.after(1000), 166);
  });
}
