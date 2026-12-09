import 'package:design/glyphs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/budget.dart';

import '../support/fake_book.dart';

void main() {
  test('the page book keeps its reads and view, and forwards nothing '
      '(R101-7)', () {
    final fake = FakeBook(
      entries: [spend('a', 300, month: 9)],
      budgets: const [Budget('飲食', 1000)],
    );
    final book = pageBook(fake);
    expect(book.reads, same(fake));
    expect(book.view.amountsHidden, isFalse);
    expect(book.glyphOf('food'), Glyph.tag);
    expect(book.money(1234), contains('1,234'));
    expect(book.watch(), isNotNull);
  });

  test('amounts hidden by the view are written as dots', () {
    final book = pageBook(FakeBook(amountsHidden: true));
    expect(book.money(1234), isNot(contains('1,234')));
  });
}
