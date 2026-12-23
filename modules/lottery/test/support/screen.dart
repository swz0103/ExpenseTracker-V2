import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/feature/lottery_scope.dart';
import 'package:shell/book.dart';

import 'fake_book.dart';
import 'fake_frame.dart';

export 'fake_book.dart';
export 'fake_frame.dart';

/// What the page is given: [book] in [frame].
LotteryScope scopeOf(FakeBook book, [FakeFrame? frame]) {
  final given = frame ?? FakeFrame();
  return LotteryScope(
    PageContext(book: given, edits: given, nav: given),
    book,
    book,
  );
}

/// [child] on a screen of 360 dp, tall enough for the whole of it.
Future<void> onScreen(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1080, 4800);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      home: Scaffold(body: SafeArea(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

/// A card, scrolled as the page scrolls it.
Future<void> onCard(WidgetTester tester, Widget card) =>
    onScreen(tester, SingleChildScrollView(child: card));

/// The period's own invoices: two that won, two that did not.
final autumnEntries = [
  bought('AA10186005', day: 12, amount: 268, shop: '全聯'),
  bought('AB10180017', month: 10, day: 3, amount: 100),
  bought('AC55555555', day: 11, amount: 1000, shop: '燦坤'),
  bought('AD66666666', day: 9, amount: 50),
];
