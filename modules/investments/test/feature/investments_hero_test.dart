import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/feature/investments_hero.dart';

import '../support/fake_investments.dart';

void main() {
  testWidgets('the market value, what is not realised, and no rate '
      'without trades', (tester) async {
    final book = FakeInvestments(
      holdings: const [
        Holding('2330', '台積電', shares: 100, price: 600, cost: 50000, change: 0),
      ],
      quotedOn: DateTime.utc(2026, 10, 8),
    );
    await onScreen(tester, InvestHero(book: pageBook(book)));
    expect(find.text('市值'), findsOneWidget);
    expect(find.text('60,000'), findsOneWidget);
    expect(find.text('+10,000'), findsOneWidget);
    expect(find.text('資料不足'), findsOneWidget);
  });

  testWidgets('a holding row opens its holding', (tester) async {
    final book = FakeInvestments(quoted: {'2330'});
    var opened = 0;
    await onScreen(
      tester,
      HoldingRow(
        book: pageBook(book),
        held: const Holding(
          '2330',
          '台積電',
          shares: 100,
          price: 600,
          cost: 50000,
          change: 100,
        ),
        onTap: () => opened++,
      ),
    );
    await tester.tap(find.text('台積電'));
    expect(opened, 1);
  });
}
