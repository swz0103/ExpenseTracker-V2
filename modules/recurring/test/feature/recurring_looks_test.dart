import 'package:design/glyphs.dart';
import 'package:design/theme.dart' show Palette, ToolColors;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/src/feature/recurring_looks.dart';
import 'package:ledger_entries/model/recurring.dart';
import 'package:shell/book.dart';

import '../support/fake_reads.dart';

void main() {
  const netflix = Recurring(
    id: 'nf',
    name: 'Netflix',
    amount: 1599,
    day: 5,
    account: 'usd',
    category: 'fun',
  );
  const pay = Recurring(
    id: 'pay',
    name: '薪水',
    amount: 50000,
    day: 5,
    income: true,
    account: 'bank',
    category: 'pay',
  );

  test('the pages of 定期交易, the first opened from elsewhere by its id', () {
    expect(RecurringPages.main, const PageKey('recurring.recurring'));
    expect({
      RecurringPages.main,
      RecurringPages.manage,
      RecurringPages.subscriptions,
      RecurringPages.paused,
    }, hasLength(4));
    expect(ToolColors.recurring, Palette.orange);
  });

  test('an item\'s amount in its account\'s currency, said with its '
      'direction, or in dots while hidden', () {
    final book = FakeBook([netflix, pay]);
    final scope = book.scope();
    expect(scope.amountOf(netflix), 'USD 15.99');
    expect(scope.amountOf(pay), '+50,000');
    expect(scope.spokenOf(netflix), contains('支出'));
    expect(scope.spokenOf(pay), '收入 50,000 元');
    expect(scope.glyphOf(pay), Glyph.other);
    expect(scope.today, DateTime.utc(2026, 10, 20));
    book.hidden = true;
    expect(scope.amountOf(netflix), '••••');
    expect(scope.amountOf(pay), '+••••');
    expect(scope.shown.money(1), '••••');
  });

  testWidgets('the app\'s form is opened on the book of the page', (
    tester,
  ) async {
    final book = FakeBook([pay]);
    await tester.pumpWidget(
      onPhone(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => book.scope().edit(context, item: pay),
            child: const Text('edit'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('edit'));
    expect(book.asked, ['edit pay']);
    expect(book.scope().watch(market: true), book.changes);
    expect(book.watched, contains(BookTopic.market));
  });
}
