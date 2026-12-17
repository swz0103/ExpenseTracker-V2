import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_cards/src/model/card_book.dart';

import '../support/fake_cards.dart';

void main() {
  test('a card\'s book gives the policy the card is billed by, and the '
      'statement the policy closed', () {
    final cards = FakeCards();
    final CardBook book = cards;
    final card = book.account('card');
    expect(book.billing.billingDays(card), (closing: 20, due: 5));
    expect(book.statement(card), book.billing.closedBy(card, cards.today));
    final e = spend('a', DateTime.utc(2026, 10, 21), 500);
    expect(book.billing.billedPeriods(card, e, cards.today), 1);
  });
}
