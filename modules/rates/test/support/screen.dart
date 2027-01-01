import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/src/feature/rates_scope.dart';
import 'package:shell/book.dart';

import 'fake_book.dart';
import 'fake_frame.dart';

export 'fake_book.dart';
export 'fake_frame.dart';

/// What a page is given: [book] in [frame], opened on [id]; the calculator
/// answers [typed], and the currency it was opened for goes into the
/// frame's `asked`.
RatesScope scopeOf(FakeBook book, {FakeFrame? frame, String? id, int? typed}) {
  final given = frame ?? FakeFrame();
  return RatesScope(
    PageContext(book: given, edits: given, nav: given, id: id),
    book,
    book,
    (_, {required code}) async {
      given.asked.add('type $code');
      return typed;
    },
  );
}

/// [child] on a screen of 360 dp, tall enough for the whole of it, its
/// words [scale] times as large.
Future<void> onScreen(
  WidgetTester tester,
  Widget child, {
  double scale = 1,
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(1080, 4800);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      home: Scaffold(body: SafeArea(child: child)),
    ),
  );
  settle ? await tester.pumpAndSettle() : await tester.pump();
}

/// A part of a page, scrolled as the page scrolls it.
Future<void> onCard(WidgetTester tester, Widget card, {double scale = 1}) =>
    onScreen(tester, SingleChildScrollView(child: card), scale: scale);

/// The app left and come back to.
void backToApp(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}
