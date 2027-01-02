import 'package:domain/investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';

import '../support/fake_investments.dart';
import '../support/past_scope.dart';

void main() {
  const etf = Holding(
    '0050',
    '元大台灣50',
    shares: 2000,
    price: 60,
    cost: 100000,
    change: 0,
  );
  FakeInvestments book([List<Entry> entries = const []]) =>
      FakeInvestments(holdings: const [etf], entries: [...entries]);

  Future<void> pick(WidgetTester tester, String typed, String row) async {
    await tapOn(tester, '選股票');
    await tester.enterText(find.byType(TextField).last, typed);
    await tester.pumpAndSettle();
    await tapOn(tester, row);
  }

  testWidgets('a buy typed on the app\'s own keys, its day not remembered, '
      'is kept and taken back', (tester) async {
    final of = book();
    await openPast(tester, of);
    await tapOn(tester, '加一筆');
    await pick(tester, '台積', '台積電');
    expect(find.text('台積電  2330'), findsOneWidget);
    await typeInto(tester, '現在的股數', '1000');
    await typeInto(tester, '均價', '41.35');
    await tapOn(tester, '完成');

    final kept = of.entries.single;
    expect(
      (kept.holding, kept.shares, kept.amount, kept.fee, kept.type),
      ('2330', 1000, 41350, 0, EntryType.buy),
    );
    expect((kept.account, kept.isUndated), (pastInvestmentsId, true));
    expect(kept.date, DateTime.utc(2026, 1, 1));
    expect(find.text('加進過往投資了'), findsOneWidget);
    await tapOn(tester, '復原');
    expect(of.entries, isEmpty);
  });

  testWidgets('what is missing is said, one at a time', (tester) async {
    final of = book();
    await openPast(tester, of, picked: DateTime.utc(2025, 3, 10));
    await tapOn(tester, '加一筆');
    await tapOn(tester, '賣出');
    await tapOn(tester, '完成');
    expect(find.text('先選股票'), findsOneWidget);
    await pick(tester, '0050', '元大台灣50');
    await tapOn(tester, '完成');
    expect(find.text('還沒填股數'), findsOneWidget);
    await typeInto(tester, '股數', '500');
    expect(find.text('還沒填股數'), findsNothing);
    await tapOn(tester, '完成');
    expect(find.text('還沒填均價'), findsOneWidget);
    await typeInto(tester, '均價', '50');
    await tapOn(tester, '完成');
    // Only a buy may leave its day out.
    expect(find.text('還沒選日期'), findsOneWidget);
    expect(find.text('不記得'), findsNothing);
    await tapOn(tester, '選日期');
    expect(find.text('2025/3/10'), findsOneWidget);
    await tapOn(tester, '完成');
    final kept = of.entries.single;
    expect((kept.type, kept.amount), (EntryType.sell, 25000));
    expect(kept.date, DateTime.utc(2025, 3, 10));
  });

  testWidgets('shares given (配股) have no price', (tester) async {
    final of = book();
    await openPast(tester, of, picked: DateTime.utc(2024, 9, 2));
    await tapOn(tester, '加一筆');
    await pick(tester, '0050', '元大台灣50');
    await tapOn(tester, '配股');
    expect(find.text('均價'), findsNothing);
    await typeInto(tester, '股數', '85');
    await tapOn(tester, '選日期');
    await tapOn(tester, '完成');
    final kept = of.entries.single;
    expect(
      (kept.type, kept.shares, kept.amount, kept.split),
      (EntryType.dividend, 85, 0, false),
    );
  });

  testWidgets('a day picked is let go of by 不記得', (tester) async {
    final of = book();
    await openPast(tester, of, picked: DateTime.utc(2024, 9, 2));
    await tapOn(tester, '加一筆');
    // With no day no split is worked out: the shares are today's.
    expect(find.text('現在的股數'), findsOneWidget);
    await tapOn(tester, '選日期');
    expect(find.text('2024/9/2'), findsOneWidget);
    expect(find.text('股數'), findsOneWidget);
    await tapOn(tester, '不記得');
    expect(find.text('2024/9/2'), findsNothing);
    expect(find.text('現在的股數'), findsOneWidget);
  });

  group('a trade of a statement', () {
    final sold = past(
      's',
      type: EntryType.sell,
      shares: 83,
      amount: 4350,
      fee: 20,
      tax: 14,
      dayTrade: true,
      day: DateTime.utc(2025, 11, 20),
    );

    testWidgets('keeps its sum, its fee and tax while only its day is '
        'changed', (tester) async {
      final of = book([sold]);
      await openPast(tester, of, picked: DateTime.utc(2025, 11, 21));
      await tapOn(tester, '元大台灣50 0050');
      expect(find.text('改過往投資'), findsOneWidget);
      expect(find.text('另有手續費 20、交易稅 14'), findsOneWidget);
      await tapOn(tester, '2025/11/20');
      await tapOn(tester, '完成');
      final kept = of.entries.single;
      // 83 × 52.4096 is 4,349.9968: the 4,350 it came to stays.
      expect(
        (kept.id, kept.amount, kept.fee, kept.tax, kept.dayTrade),
        ('s', 4350, 20, 14, true),
      );
      expect(kept.date, DateTime.utc(2025, 11, 21));
      expect(find.text('改好了'), findsOneWidget);
      await tapOn(tester, '復原');
      expect(of.entries.single.date, DateTime.utc(2025, 11, 20));
    });

    testWidgets('is worked out again once a figure is changed', (tester) async {
      final of = book([sold]);
      await openPast(tester, of);
      await tapOn(tester, '元大台灣50 0050');
      await typeInto(tester, '均價', '70');
      await tapOn(tester, '完成');
      expect(of.entries.single.amount, 5810);
    });

    testWidgets('has the price it was written with', (tester) async {
      final of = book([
        past(
          'p',
          shares: 3,
          amount: 289,
          price: 96.35,
          day: DateTime.utc(2025, 3, 10),
        ),
      ]);
      await openPast(tester, of, picked: DateTime.utc(2025, 3, 11));
      await tapOn(tester, '元大台灣50 0050');
      expect(find.text('96.35'), findsOneWidget);
      await tapOn(tester, '2025/3/10');
      await tapOn(tester, '完成');
      final kept = of.entries.single;
      expect((kept.amount, kept.price), (289, 96.35));
    });

    testWidgets('kept without its price takes it, its sum as it was', (
      tester,
    ) async {
      // 5 at 96.35 are 481.75, which the broker wrote as 481.
      final of = book([
        past('p', shares: 5, amount: 481, day: DateTime.utc(2025, 3, 10)),
      ]);
      await openPast(tester, of);
      await tapOn(tester, '元大台灣50 0050');
      expect(find.text('96.2'), findsOneWidget);
      await typeInto(tester, '均價', '96.35');
      await tapOn(tester, '完成');
      expect((of.entries.single.amount, of.entries.single.price), (481, 96.35));
    });

    testWidgets('a buy says its fee alone, hidden as amounts are', (
      tester,
    ) async {
      final of = book([past('b', fee: 20, day: DateTime.utc(2025, 3, 10))]);
      await openPast(tester, of);
      await tapOn(tester, '元大台灣50 0050');
      expect(find.text('另有手續費 20'), findsOneWidget);
    });
  });

  testWidgets('one not remembered stays where it was put', (tester) async {
    final of = book([past('u')]);
    await openPast(tester, of);
    await tapOn(tester, '元大台灣50 0050');
    await typeInto(tester, '現在的股數', '900');
    await tapOn(tester, '完成');
    final kept = of.entries.single;
    expect((kept.shares, kept.amount), (900, 45000));
    expect((kept.date, kept.isUndated), (DateTime.utc(2025, 12, 31), true));
  });

  testWidgets('deleted, and brought back', (tester) async {
    final of = book([past('u')]);
    await openPast(tester, of);
    await tapOn(tester, '元大台灣50 0050');
    await tester.tap(find.byTooltip('刪除'));
    await tester.pumpAndSettle();
    expect(of.entries, isEmpty);
    expect(find.text('刪掉了'), findsOneWidget);
    await tapOn(tester, '復原');
    expect(of.entries.single.id, 'u');
  });

  testWidgets('what the book refuses is said, and the sheet stays', (
    tester,
  ) async {
    final of = book([past('u')])..past.refusal = '持股不夠賣';
    await openPast(tester, of);
    await tapOn(tester, '元大台灣50 0050');
    await typeInto(tester, '現在的股數', '900');
    await tapOn(tester, '完成');
    expect(find.text('持股不夠賣'), findsOneWidget);
    expect(find.text('改過往投資'), findsOneWidget);
    expect(of.entries.single.shares, 1000);
    await tester.tap(find.byTooltip('刪除'));
    await tester.pumpAndSettle();
    expect(of.entries, hasLength(1));
  });

  testWidgets('leaving with something typed asks first', (tester) async {
    await openPast(tester, book());
    await tapOn(tester, '加一筆');
    await typeInto(tester, '現在的股數', '5');
    await tapOn(tester, '取消');
    expect(find.text('加一筆過往投資'), findsOneWidget);
  });
}
