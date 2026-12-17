import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/feature/investments_hero.dart';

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

  group('a holding row reads out its shares and gain each in its place', () {
    Future<String> readOut(
      WidgetTester tester, {
      required bool hidden,
      required Holding held,
    }) async {
      final semantics = tester.ensureSemantics();
      final book = FakeInvestments(quoted: {held.code}, hidden: hidden);
      await onScreen(
        tester,
        HoldingRow(book: pageBook(book), held: held, onTap: () {}),
      );
      final code = find.textContaining('${held.code} · ');
      expect(code, findsOneWidget);
      // The row is read as one: its name, then this line, then the price.
      final lines = tester.getSemantics(code).label.split('\n');
      semantics.dispose();
      expect(lines.first, held.name);
      return lines[1];
    }

    const held = Holding(
      '2330',
      '台積電',
      shares: 100,
      price: 600,
      cost: 50000,
      change: 100,
    );

    testWidgets('shown: the gain with its direction in words', (tester) async {
      expect(
        await readOut(tester, hidden: false, held: held),
        '2330 · 100 股 · 損益 賺 10,000 元',
      );
    });

    testWidgets('hidden: 金額已隱藏 for each, never the dots, and the gain '
        'not said where the shares are', (tester) async {
      expect(
        await readOut(tester, hidden: true, held: held),
        '2330 · 金額已隱藏 股 · 損益 金額已隱藏',
      );
      expect(find.text('2330 · •••• 股 · 損益 ••••'), findsOneWidget);
    });

    testWidgets('no gain: its 0 is not taken for one in the shares', (
      tester,
    ) async {
      expect(
        await readOut(
          tester,
          hidden: false,
          held: const Holding(
            '2330',
            '台積電',
            shares: 1000,
            price: 50,
            cost: 50000,
            change: 0,
          ),
        ),
        '2330 · 1,000 股 · 損益 0 元',
      );
    });
  });
}
