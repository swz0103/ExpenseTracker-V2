import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/src/feature/recurring_rows.dart';
import 'package:ledger_entries/model/recurring.dart';
import 'package:ledger_recurring/src/model/words.dart';

import '../support/fake_reads.dart';

/// Review 47 2: a recurring row is read with its amount, spending or
/// income.
void main() {
  final rent = Recurring(
    id: 'rent',
    name: '房租',
    amount: 12000,
    day: 5,
    account: 'bank',
    category: '居家',
    start: DateTime.utc(2026, 1, 5),
  );
  const pay = Recurring(
    id: 'pay',
    name: '薪水',
    amount: 50000,
    day: 5,
    income: true,
    account: 'bank',
    category: '薪水',
  );

  Future<FakeBook> show(
    WidgetTester tester,
    Recurring item, {
    bool grey = true,
    List<String>? lines,
    Widget? trailing,
  }) async {
    final book = FakeBook([item]);
    await tester.pumpWidget(
      onPhone(
        RecurringRow(
          scope: book.scope(),
          item: item,
          grey: grey,
          lines: lines,
          trailing: trailing,
          onTap: () => book.asked.add('tap'),
        ),
      ),
    );
    return book;
  }

  testWidgets('the row says its amount after its name and rhythm', (
    tester,
  ) async {
    big(tester);
    await show(tester, rent);
    expect(
      find.bySemanticsLabel(RegExp(r'^房租，.*，支出 12,000 元$')),
      findsOneWidget,
    );
    await show(tester, pay);
    expect(
      find.bySemanticsLabel(RegExp(r'^薪水，.*，收入 50,000 元$')),
      findsOneWidget,
    );
    expect(find.text('+50,000'), findsOneWidget);
  });

  testWidgets('a running item says when it is next; its lines take the '
      'second line\'s place; a tap opens it', (tester) async {
    big(tester);
    final book = await show(tester, rent, grey: false);
    expect(find.text('下次 11/5'), findsOneWidget);
    expect(find.text('每月 5 日 · 銀行'), findsOneWidget);
    await tester.tap(find.text('房租'));
    expect(book.asked, ['tap']);
    await show(
      tester,
      rent,
      grey: false,
      lines: ['一年 144,000', '每月 12,000'],
      trailing: const Text('end'),
    );
    expect(find.text('一年 144,000 · 每月 12,000'), findsOneWidget);
    expect(find.text('end'), findsOneWidget);
    expect(find.textContaining('下次'), findsNothing);
  });

  testWidgets('an item that never falls again has no next day', (tester) async {
    big(tester);
    final over = Recurring(
      id: 'over',
      name: '舊房租',
      amount: 100,
      day: 5,
      account: 'bank',
      category: '居家',
      start: DateTime.utc(2025, 1, 5),
      end: DateTime.utc(2025, 6, 5),
    );
    await show(tester, over, grey: false);
    expect(find.textContaining('下次'), findsNothing);
  });

  testWidgets('R95-3: a next day of another year says its year', (
    tester,
  ) async {
    final tax = Recurring(
      id: 'tax',
      name: '牌照稅',
      amount: 100,
      day: 1,
      unit: RepeatUnit.year,
      account: 'bank',
      category: '稅',
      start: DateTime.utc(2027, 4, 1),
    );
    await show(tester, tax, grey: false);
    expect(find.text('下次 2027/4/1'), findsOneWidget);
  });

  testWidgets('a tag and a figure cell', (tester) async {
    big(tester);
    await tester.pumpWidget(
      onPhone(
        const Column(
          children: [
            RecurringTag('下次 11/5', color: Colors.orange),
            RecurringFigureCell(label: '還沒扣', value: '480'),
          ],
        ),
      ),
    );
    expect(find.text('下次 11/5'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('還沒扣 480')), findsOneWidget);
  });

  test('how often an item comes round', () {
    final friday = DateTime.utc(2026, 3, 13);
    Recurring item(RepeatUnit unit, {int every = 1, DateTime? start}) =>
        Recurring(
          id: 'x',
          name: 'x',
          amount: 1,
          day: 5,
          account: 'bank',
          category: 'c',
          unit: unit,
          every: every,
          start: start,
        );
    expect(rhythmOf(item(RepeatUnit.month)), '每月 5 日');
    expect(rhythmOf(item(RepeatUnit.month, every: 3)), '每 3 個月 5 日');
    expect(
      rhythmOf(item(RepeatUnit.week, every: 2, start: friday)),
      '每 2 週 週五',
    );
    expect(rhythmOf(item(RepeatUnit.week)), '每週');
    expect(rhythmOf(item(RepeatUnit.year, start: friday)), '每年 3/13');
    expect(rhythmOf(item(RepeatUnit.year)), '每年');
    expect(rhythmOf(item(RepeatUnit.day, every: 10)), '每 10 天');
  });
}
