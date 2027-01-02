import 'package:design/keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/calc/past_drafts.dart';
import 'package:ledger_investments/src/feature/investments_looks.dart';
import 'package:ledger_investments/src/feature/past_page.dart';

import 'fake_investments.dart';

/// A past trade of 0050 unless told otherwise; on a day not remembered when
/// [day] is null.
Entry past(
  String id, {
  EntryType type = EntryType.buy,
  String code = '0050',
  int shares = 1000,
  int amount = 50000,
  DateTime? day,
  int fee = 0,
  int tax = 0,
  bool dayTrade = false,
  double? price,
}) => pastTrade(
  id: id,
  type: type,
  code: code,
  shares: shares,
  amount: amount,
  day: day,
  undated: () => DateTime.utc(2025, 12, 31),
  fee: fee,
  tax: tax,
  dayTrade: dayTrade,
  price: price,
);

/// What the pages of 過往投資 are given over [book], its picker giving
/// [picked].
PastScope scopeOf(FakeInvestments book, {DateTime? picked}) =>
    PastScope(pageBook(book), fakeLooks(picked: picked));

/// 過往投資 over [book] on a phone; what it asked of the shell.
Future<FakeFrame> openPast(
  WidgetTester tester,
  FakeInvestments book, {
  DateTime? picked,
  double height = 1400,
}) async {
  final frame = FakeFrame(book);
  await onScreen(
    tester,
    PastInvestmentsPage(
      scope: scopeOf(book, picked: picked),
      nav: frame,
    ),
    height: height,
  );
  return frame;
}

Future<void> tapOn(WidgetTester tester, String words) async {
  await tester.tap(find.text(words).last);
  await tester.pumpAndSettle();
}

/// Types [keys] on the app's own number keys into the box called [label].
Future<void> typeInto(WidgetTester tester, String label, String keys) async {
  await tester.tap(boxOf(label));
  await tester.pumpAndSettle();
  for (final key in ['C', ...keys.split('')]) {
    await tester.tap(find.byKey(Keys.pad(key)));
    await tester.pumpAndSettle();
  }
}

/// The box a number is typed in, by the word over it.
Finder boxOf(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
  matching: find.byType(TextField),
);
