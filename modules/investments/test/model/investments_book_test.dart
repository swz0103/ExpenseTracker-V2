import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/model/investments_book.dart';

import '../support/fake_investments.dart';

void main() {
  test('a book answers the pages through the interface: its holdings, '
      'returns and quotes, whose listeners hear a change', () async {
    final quotes = FakeQuotes();
    final InvestmentsBook book = FakeInvestments(
      holdings: const [
        Holding('2330', '台積電', shares: 100, price: 600, cost: 1, change: 0),
      ],
      quotes: quotes,
    );
    expect(book.holdings.single.code, '2330');
    expect(book.returns.rate(), isNull);
    var heard = 0;
    void listener() => heard++;
    book.quotes!.addListener(listener);
    quotes.tell();
    book.quotes!.removeListener(listener);
    quotes.tell();
    expect(heard, 1);
    await book.quotes!.refresh(force: true);
    expect(quotes.refreshed, [true]);
  });
}
