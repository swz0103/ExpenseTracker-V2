import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_cards/src/calc/card_summary.dart';
import 'package:ledger_cards/src/feature/card_timeline.dart';

import '../support/fake_cards.dart';

Future<void> _show(
  WidgetTester tester,
  DateTime day, {
  double text = 1,
  VoidCallback? onMove,
}) async {
  final cards = FakeCards();
  await tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(text)),
        child: Scaffold(
          body: CardTimeline(
            card: CardSummary.of(
              cards.account('card'),
              book: cards,
              today: day,
            ),
            color: AppColors.card,
            onMoveClose: onMove ?? () {},
          ),
        ),
      ),
    ),
  );
}

void main() {
  List<String> order(WidgetTester tester, {bool down = false}) {
    double at(String words) {
      final place = tester.getTopLeft(find.text(words));
      return down ? place.dy : place.dx;
    }

    return ['結帳', '今天', '繳款', '下次結帳']..sort((a, b) => at(a).compareTo(at(b)));
  }

  // Closed 10/20, due 11/5, next close 11/20.
  testWidgets('the days stand in their order, today where it falls', (
    tester,
  ) async {
    await _show(tester, DateTime.utc(2026, 10, 25));
    expect(order(tester), ['結帳', '今天', '繳款', '下次結帳']);
    // Due today: still ahead of today, not gone by.
    await _show(tester, DateTime.utc(2026, 11, 5));
    expect(order(tester), ['結帳', '今天', '繳款', '下次結帳']);
    await _show(tester, DateTime.utc(2026, 11, 6));
    expect(order(tester), ['結帳', '繳款', '今天', '下次結帳']);
  });

  testWidgets('one under another with large text', (tester) async {
    await _show(tester, DateTime.utc(2026, 11, 6), text: 2);
    expect(order(tester, down: true), ['結帳', '繳款', '今天', '下次結帳']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('下次結帳 is a button, read with its day and what it does', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var moved = 0;
    await _show(tester, DateTime.utc(2026, 10, 25), onMove: () => moved++);
    final node = tester.getSemantics(find.bySemanticsLabel('下次結帳，11/20'));
    expect(node.flagsCollection.isButton, isTrue);
    expect(node.hint, '遇假日可以前後調整 7 天內');
    await tester.tap(find.text('下次結帳'));
    expect(moved, 1);
    semantics.dispose();
  });

  testWidgets('each day is read on its own, today with its place in the '
      'cycle', (tester) async {
    final semantics = tester.ensureSemantics();
    await _show(tester, DateTime.utc(2026, 10, 25));
    for (final words in ['結帳，10/20', '今天，10/25，這一期的第 5 天，共 31 天', '繳款，11/5']) {
      expect(find.semantics.byLabel(words), findsOneWidget, reason: words);
    }
    semantics.dispose();
  });
}
