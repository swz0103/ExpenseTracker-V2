import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_cards/model/card_book.dart';

import '../support/fake_cards.dart';

void main() {
  test('a card\'s book gives the policy the card is billed by, and the '
      'statement the policy closed', () {
    final CardBook book = FakeCards();
    final card = book.account('card');
    expect(book.billing.billingDays(card), (closing: 20, due: 5));
    expect(book.statement(card), book.billing.closedBy(card, book.today));
    expect(book.billing.instalments(300, 3), [300]);
    final e = spend('a', DateTime.utc(2026, 10, 21), 500);
    expect(book.billing.billed(card, e, book.today), 500);
    expect(book.billing.billedPeriods(card, e, book.today), 1);
  });
}
