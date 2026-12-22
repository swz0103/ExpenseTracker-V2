import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recap/src/feature/recap_looks.dart';

import 'fake_reads.dart';

export 'fake_reads.dart';

/// What a card of [reads] is drawn from.
RecapScope scopeOf(FakeReads reads, {bool hidden = false}) =>
    RecapScope(reads, looksOf(), hidden: hidden);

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

/// The month every card here looks back on.
final YearMonth month = september;
