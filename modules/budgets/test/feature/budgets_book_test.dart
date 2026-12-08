import 'package:design/glyphs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/budget.dart';

import '../support/fake_book.dart';

void main() {
  test('the page book passes each read and change to the book', () {
    final fake = FakeBook(
      entries: [spend('a', 300, month: 9)],
      budgets: const [Budget('飲食', 1000)],
    );
    final book = pageBook(fake);
    expect(book.service, same(fake.service));
    expect(book.amountsHidden, isFalse);
    expect(book.spendingCategories, hasLength(3));
    expect(book.category('交通').icon, 'car');
    expect(book.tags, ['旅行']);
    expect(book.today, fake.today);
    expect(book.firstDay, DateTime.utc(2026, 9, 2));
    expect(book.revision, 0);
    expect(book.budgets.single.category, '飲食');
    expect(book.budgetFor('飲食').limit, 1000);
    expect(book.expense(2026, 9), 300);
    expect(book.inMonth(2026, 9).single.id, 'a');
    expect(book.byId('a')?.amount, 300);
    expect(book.parentOf('早餐'), '飲食');
    expect(book.glyphOf('food'), Glyph.tag);
    expect(book.money(1234), contains('1,234'));
    expect(book.watch(), isNotNull);
    book.setBudget('交通', 50, carry: true);
    expect(fake.budgetFor('交通').carry, isTrue);
    final undo = book.removeBudget('交通')!;
    undo();
    expect(book.revision, 3);
  });

  test('amounts hidden are written as dots', () {
    final book = pageBook(FakeBook(amountsHidden: true));
    expect(book.money(1234), isNot(contains('1,234')));
  });
}
