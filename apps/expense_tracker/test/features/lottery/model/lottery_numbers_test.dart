import 'dart:convert';

import 'package:core/foundation_values.dart' show YearMonth;
import 'package:expense_tracker/src/core/formatting/json_fields.dart';
import 'package:expense_tracker/src/features/lottery/model/lottery_numbers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/ledger_lottery.dart';

void main() {
  final autumn = DrawPeriod(YearMonth(2026, 9));

  WinningNumbers numbers(String special, {bool typed = false}) =>
      WinningNumbers(
        special: special,
        grand: '76160702',
        first: const ['02096005', '28745017', '76740352'],
        typed: typed,
      );

  LotteryNumbers read(Object? kept) => LotteryNumbers()
    ..keepInMemory(JsonFields({'winningNumbers': kept}), const JsonFields({}));

  test('what is written is read again, zeros in front and all', () {
    final kept = LotteryNumbers()
      ..keep({
        autumn: numbers('00006522'),
        autumn.next: numbers('97606522', typed: true),
      });
    final written = jsonDecode(jsonEncode(kept.plainFields)) as Map;
    final again = read(written['winningNumbers']);
    expect(again[autumn], numbers('00006522'));
    expect(again[autumn.next], numbers('97606522', typed: true));
    expect(again[autumn.previous], isNull);
  });

  test("the ministry's take the place of those typed in, others stay", () {
    final kept = LotteryNumbers()
      ..keep({
        autumn: numbers('11111111', typed: true),
        autumn.previous: numbers('22222222', typed: true),
      });
    var heard = 0;
    kept.watch(const {LotteryTopic.numbers}).addListener(() => heard++);
    kept.keep({autumn: numbers('97606522')});
    expect(kept[autumn], numbers('97606522'));
    expect(kept[autumn.previous]?.typed, isTrue);
    expect(heard, 1);
    // The same again changes nothing.
    kept.keep({autumn: numbers('97606522')});
    expect(heard, 1);
  });

  test('the earliest period there is', () {
    expect(LotteryNumbers().earliest, isNull);
    final kept = LotteryNumbers()
      ..keep({
        autumn: numbers('11111111'),
        autumn.previous: numbers('11111111'),
        autumn.next: numbers('11111111'),
      });
    expect(kept.earliest, autumn.previous);
  });

  test('a period or a number that does not read is left out alone', () {
    final good = {
      'special': '97606522',
      'grand': '76160702',
      'first': ['02096005'],
      'typed': false,
    };
    final kept = read({
      '2026-09': good,
      '2026-13': good,
      '0000-01': good,
      'soon': good,
      '2026-07': {...good, 'special': '123'},
      '2026-05': {...good, 'first': <String>[]},
      '2026-03': {...good}..remove('grand'),
      '2026-01': 'nothing',
    });
    expect(kept.of(LotteryTopic.numbers), hasLength(2));
    expect(kept[autumn]?.special, '97606522');
    expect(read('nothing').earliest, isNull);
    expect(read(null).earliest, isNull);
  });
}
