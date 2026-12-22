import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:ledger_loans/src/feature/settled_page.dart';
import 'package:shell/book.dart';

import '../support/fake_book.dart';

void main() {
  BookAccount person(String id, String name) => BookAccount(
    id: id,
    name: name,
    kind: AccountKind.receivable,
    currency: 'TWD',
  );

  testWidgets('whoever owes nothing, with the day of the last dealing; a '
      'tap opens their page', (tester) async {
    final b = FakeBook(
      accounts: [
        person('amy', 'Amy'),
        person('ben', 'Ben'),
        person('cat', '小美'),
      ],
      balances: {'amy': 1200},
      entries: {
        'ben': [
          transfer(
            'b',
            DateTime.utc(2026, 10, 1),
            300,
            from: 'ben',
            to: 'bank',
          ),
          transfer('a', DateTime.utc(2025, 9, 1), 300, from: 'bank', to: 'ben'),
        ],
      },
    );
    await tester.pumpWidget(onPhone(SettledPage(page: b.page(), debts: b)));
    expect(find.text('已結清'), findsOneWidget);
    expect(find.text('Amy'), findsNothing);
    expect(find.text('上次往來 10/1'), findsOneWidget);
    expect(find.text('還沒有紀錄'), findsOneWidget);
    // Nothing to collect from any of them.
    expect(find.text('收回'), findsNothing);
    await tester.tap(find.text('Ben'));
    expect(b.asked, ['open loans.account ben']);
  });

  testWidgets('people and loans put away stand under 已封存, with 恢復 and '
      'then 復原', (tester) async {
    final semantics = tester.ensureSemantics();
    final b = FakeBook(
      accounts: [
        person('amy', 'Amy'),
        const BookAccount(
          id: 'car',
          name: '車貸',
          kind: AccountKind.loan,
          currency: 'TWD',
        ),
      ],
      away: ['amy', 'car'],
    );
    await tester.pumpWidget(onPhone(SettledPage(page: b.page(), debts: b)));
    // Not among the settled, nor told that nobody is.
    expect(find.text('還沒有紀錄'), findsNothing);
    expect(find.text('沒有已結清的人'), findsNothing);
    expect(find.text('已封存'), findsOneWidget);
    expect(find.text('代墊'), findsOneWidget);
    expect(find.text('貸款'), findsOneWidget);
    tester.semantics.tap(find.semantics.byLabel('恢復 車貸'));
    await tester.pump();
    expect(find.text('已恢復「車貸」'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.tap(find.text('復原'));
    expect(b.asked, ['unarchive car', 'undo car']);
    semantics.dispose();
  });

  testWidgets('nobody settled says so', (tester) async {
    final b = FakeBook(
      accounts: [person('amy', 'Amy')],
      balances: {'amy': 1200},
    );
    await tester.pumpWidget(onPhone(SettledPage(page: b.page(), debts: b)));
    expect(find.text('沒有已結清的人'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    expect(b.asked, ['back']);
  });
}
