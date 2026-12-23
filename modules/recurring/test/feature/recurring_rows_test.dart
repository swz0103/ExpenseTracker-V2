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
    int? yearly,
    Widget? trailing,
  }) async {
    final book = FakeBook([item]);
    await tester.pumpWidget(
      onPhone(
        RecurringRow(
          scope: book.scope(),
          item: item,
          grey: grey,
          yearly: yearly,
          total: 288000,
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

  testWidgets('a running item says when it is next, and what it costs a '
      'year; a tap opens it', (tester) async {
    big(tester);
    final book = await show(tester, rent, grey: false);
    expect(find.text('下次 10/5'), findsOneWidget);
    // Which account it is on is read out, and on its form.
    expect(find.text('每月 5 日'), findsOneWidget);
    await tester.tap(find.text('房租'));
    expect(book.asked, ['tap']);
    await show(
      tester,
      rent,
      grey: false,
      yearly: 144000,
      trailing: const Text('end'),
    );
    expect(find.text('一年 144,000 ·'), findsOneWidget);
    expect(find.text('佔 50%'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp('^房租，每月 5 日 · 銀行，下次 10/5，一年 144,000 元，佔 50%，支出 12,000 元'),
      ),
      findsOneWidget,
    );
    expect(find.text('end'), findsOneWidget);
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

  testWidgets('with large text the amount goes under the words', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final book = FakeBook([rent]);
    Future<void> at(double scale) => tester.pumpWidget(
      onPhone(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: RecurringRow(scope: book.scope(), item: rent, onTap: () {}),
        ),
      ),
    );
    await at(1);
    expect(
      tester.getTopLeft(find.text('12,000')).dx,
      greaterThan(tester.getTopRight(find.text('房租')).dx),
    );
    await at(2);
    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(find.text('12,000')).dy,
      greaterThan(tester.getBottomLeft(find.text('房租')).dy),
    );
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
