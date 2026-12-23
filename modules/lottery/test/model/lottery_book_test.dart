import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/calc/draw_period.dart';
import 'package:ledger_lottery/src/model/lottery_book.dart';

import '../support/fake_book.dart';

void main() {
  test('numbers typed in are those of their period, and may be its '
      'earliest', () {
    final LotteryBook book = FakeBook(const []);
    final summer = autumn.previous;
    expect(book.numbersOf(summer), isNull);
    expect(book.earliest, autumn);
    book.type(summer, autumnNumbers);
    expect(book.numbersOf(summer), autumnNumbers);
    expect(book.earliest, summer);
  });

  test('the invoices of a period are those bought in its two months', () {
    final LotteryBook book = FakeBook([
      bought('AA00000001', month: 8, day: 31),
      bought('AA00000002', month: 9),
      bought('AA00000003', month: 10, day: 31),
      bought('AA00000004', month: 11),
    ]);
    List<String> of(DrawPeriod period) => [
      for (final invoice in book.invoicesIn(period)) invoice.number,
    ];
    expect(of(autumn), unorderedEquals(['AA00000002', 'AA00000003']));
    expect(of(autumn.next), ['AA00000004']);
  });
}
