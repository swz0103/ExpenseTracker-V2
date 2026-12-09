import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_investments.dart';

void main() {
  test('the holdings split into held and sold out, amounts as the view shows '
      'them (R101-7)', () {
    final reads = FakeInvestments(
      holdings: const [
        Holding('2330', '台積電', shares: 100, price: 600, cost: 1, change: 0),
        Holding('2317', '鴻海', shares: 0, price: 100, cost: 0, change: 0),
      ],
    );
    final book = pageBook(reads);
    expect([for (final h in book.held) h.code], ['2330']);
    expect([for (final h in book.soldOut) h.code], ['2317']);
    expect(book.money(1234), contains('1,234'));
    expect(book.shares(1000), '1,000');
    expect(book.orDots('+5'), '+5');
    expect(book.spoken(-5), isNotEmpty);
    reads.hidden = true;
    expect(book.orDots('+5'), isNot('+5'));
  });
}
