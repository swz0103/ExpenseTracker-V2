import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_recurring/src/feature/recurring_looks.dart';
import 'package:ledger_recurring/src/feature/recurring_module.dart';
import 'package:ledger_entries/model/recurring.dart';
import 'package:ledger_recurring/src/model/recurring_reads.dart';
import 'package:shell/points.dart';

import '../support/fake_reads.dart';

RecurringBook _reads(BookView book) => book as FakeBook;

void main() {
  final today = DateTime.utc(2026, 10, 20);
  final looks = FakeBook([]).looks;
  final rent = Recurring(
    id: 'rent',
    name: '房租',
    amount: 12000,
    day: 25,
    account: 'bank',
    category: 'home',
    start: DateTime.utc(2026, 1, 25),
  );
  final gym = Recurring(
    id: 'gym',
    name: '健身房',
    amount: 800,
    day: 3,
    account: 'bank',
    category: 'fun',
    start: DateTime.utc(2026, 1, 3),
  );

  test('its pages under 定期交易 and its button on 更多; installed once '
      'to a registry', () {
    final one = Contributions();
    RecurringModule.install(
      one,
      const ModuleHost(),
      reads: _reads,
      looks: looks,
    );
    expect(
      () => RecurringModule.install(
        one,
        const ModuleHost(),
        reads: _reads,
        looks: looks,
      ),
      throwsA(isA<DuplicateContribution>()),
    );
    final pages = one.of(ShellPoints.pages);
    expect(
      [for (final p in pages) (p.key, p.parent)],
      [
        (RecurringPages.main, null),
        (RecurringPages.manage, RecurringPages.main),
        (RecurringPages.subscriptions, RecurringPages.main),
        (RecurringPages.paused, RecurringPages.main),
      ],
    );
    final more = one.of(ShellPoints.moreEntries).single;
    expect(
      (more.key, more.group, more.order),
      ('recurring', MoreGroup.plans, 20),
    );
  });

  test('its line on 更多: what is due, else the next day, else none', () {
    expect(
      RecurringModule.moreDetail(FakeBook([gym, rent]), today: today),
      '1 筆到期',
    );
    expect(
      RecurringModule.moreDetail(FakeBook([rent]), today: today),
      '下一筆 10/25',
    );
    final over = Recurring(
      id: 'over',
      name: '舊',
      amount: 1,
      day: 25,
      account: 'bank',
      category: 'home',
      start: DateTime.utc(2025, 1, 25),
      end: DateTime.utc(2025, 2, 25),
    );
    // Ended, it has no next day: none is due, never 下一筆 with no day.
    expect(
      RecurringModule.moreDetail(FakeBook([over]), today: today),
      Words.noDue,
    );
    // Before one that has a day, the day of that one.
    expect(
      RecurringModule.moreDetail(FakeBook([over, rent]), today: today),
      '下一筆 10/25',
    );
    expect(RecurringModule.moreDetail(FakeBook([]), today: today), Words.noDue);
    // R95-3: a day of another year says its year.
    final yearly = Recurring(
      id: 'tax',
      name: '牌照稅',
      amount: 1,
      day: 1,
      unit: RepeatUnit.year,
      account: 'bank',
      category: 'tax',
      start: DateTime.utc(2027, 4, 1),
    );
    expect(
      RecurringModule.moreDetail(FakeBook([yearly]), today: today),
      '下一筆 2027/4/1',
    );
  });

  testWidgets('its pages and button, as the app builds them from the points', (
    tester,
  ) async {
    big(tester);
    final c = Contributions();
    RecurringModule.install(c, const ModuleHost(), reads: _reads, looks: looks);
    final book = FakeBook([rent]);
    for (final (page, title) in [
      (RecurringPages.main, '定期交易'),
      (RecurringPages.manage, '管理固定項目'),
      (RecurringPages.subscriptions, '訂閱與固定支出'),
      (RecurringPages.paused, '已暫停'),
    ]) {
      final shell = c.of(ShellPoints.pages).singleWhere((p) => p.key == page);
      await tester.pumpWidget(
        onPhone(
          Builder(builder: (context) => shell.build(context, book.page())),
        ),
      );
      expect(find.text(title), findsWidgets, reason: page.value);
    }
    final more = c.of(ShellPoints.moreEntries).single;
    await tester.pumpWidget(
      onPhone(
        Builder(
          builder: (context) => more.build(
            context,
            MoreContext(book: book, open: (p) => book.asked.add(p.value)),
          ),
        ),
      ),
    );
    expect(find.text('下一筆 10/25'), findsOneWidget);
    await tester.tap(find.text('定期交易'));
    expect(book.asked, ['recurring.recurring']);
  });
}
