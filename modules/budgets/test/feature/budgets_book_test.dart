import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/budget.dart';

import '../support/fake_book.dart';

void main() {
  test('the page book keeps its reads and view, and forwards nothing', () {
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

  test('a budget is shown one way everywhere: its name, glyph and '
      'colour', () {
    final book = pageBook(FakeBook());
    expect(
      [
        for (final key in [allSpending, allInvesting, '#旅行', '飲食'])
          book.faceOf(key),
      ],
      [
        (name: '總預算', glyph: Glyph.cash, color: AppColors.accent),
        (name: '投資買進', glyph: Glyph.investment, color: AppColors.investment),
        (name: '#旅行', glyph: Glyph.tag, color: AppColors.accent),
        (name: '飲食', glyph: Glyph.tag, color: const Color(0xFF5C9A83)),
      ],
    );
  });

  test('amounts hidden by the view are written as dots', () {
    final book = pageBook(FakeBook(amountsHidden: true));
    expect(book.money(1234), isNot(contains('1,234')));
  });
}
