import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/calc/bank_words.dart';

void main() {
  test("a shop's name in plain letters, nothing unseen in it", () {
    expect(shopName('ＡｂＣ　早餐店\u200b '), 'AbC 早餐店');
    expect(shopName('GOOGLE*COM'), 'GOOGLE*COM');
    expect(shopName(' '), '');
  });

  test('a minute of the calendar and the clock, or none', () {
    expect(
      minuteOf([2026, 12, 20, 16, 53]),
      DateTime.utc(2026, 12, 20, 16, 53),
    );
    expect(minuteOf([2028, 2, 29, 0, 0]), DateTime.utc(2028, 2, 29));
    for (final none in [
      [2026, 2, 29, 0, 0],
      [2026, 13, 1, 0, 0],
      [2026, 12, 20, 24, 0],
      [2026, 12, 20, 16, 60],
    ]) {
      expect(minuteOf(none), isNull, reason: '$none');
    }
  });
}
