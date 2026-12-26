import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';

import '../support/screen.dart';

void main() {
  const asked = Exchange(code: 'JPY', hundredths: 500);

  test('the page opens on what was last asked', () {
    expect(scopeOf(FakeBook(asked: asked)).first, asked);
  });

  test('opened on a currency, it turns that one into NT\$', () {
    final book = FakeBook(asked: asked);
    expect(
      scopeOf(book, id: 'USD').first,
      const Exchange(code: 'USD', hundredths: 500, back: true),
    );
    // One there is no place for, as an account may be kept in.
    expect(scopeOf(book, id: 'XAU').first, asked);
  });
}
