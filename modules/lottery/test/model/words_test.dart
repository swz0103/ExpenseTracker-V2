import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/calc/winning_numbers.dart';
import 'package:ledger_lottery/src/model/words.dart';

import '../support/fake_book.dart';

void main() {
  test('a period by its months, and read out in words', () {
    expect(LotteryWords.periodName(autumn), '2026 年 9–10 月');
    expect(LotteryWords.spokenPeriod(autumn), '2026 年 9 月到 10 月');
    expect(LotteryWords.nextDraw(autumn.next), '下一期 11–12 月');
  });

  test('the days to a day, the day itself 今天', () {
    expect(LotteryWords.inDays(34), '還有 34 天');
    expect(LotteryWords.inDays(0), '今天');
  });

  test('a win says how much of the number is the same', () {
    expect(
      LotteryWords.spokenWin('AA10186005', Prize.fifth),
      'AA10186005，五獎，末 4 碼一樣',
    );
    for (final prize in [Prize.special, Prize.grand, Prize.first]) {
      expect(LotteryWords.spokenWin('AA1', prize), endsWith('號碼全部一樣'));
    }
  });

  test('every prize has its own name', () {
    expect(
      [for (final prize in Prize.values) LotteryWords.prizeName(prize)],
      ['特別獎', '特獎', '頭獎', '二獎', '三獎', '四獎', '五獎', '六獎'],
    );
  });
}
