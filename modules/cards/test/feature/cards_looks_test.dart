import 'package:design/glyphs.dart';
import 'package:domain/credit_cards.dart' show BillPaid;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_cards/src/feature/cards_looks.dart';

import '../support/fake_cards.dart';

void main() {
  test('the looks hand on what the app draws', () {
    final CardsLooks given = looks([]);
    expect(given.glyphOf('food'), Glyph.card);
    expect(given.billWords(const BillPaid(), postponed: '順延'), 'BillPaid 順延');
  });
}
