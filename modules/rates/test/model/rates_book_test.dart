import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';

import '../support/fake_book.dart';

void main() {
  test('what is shown and asked is there the next time', () {
    final RatesBook book = FakeBook();
    book.show(const ['USD']);
    book.ask(const Exchange(code: 'USD', hundredths: 500, back: true));
    expect(book.shown, ['USD']);
    expect(book.asked.at(book.days.worthOf('USD')!), closeTo(161.6, 1e-9));
  });
}
