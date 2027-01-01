/// Checks 記一筆 opened for a day, as 首頁 does from a day without records:
/// what is written in it is that day's until another is picked.
library;

import 'package:design/keys.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/forms/composer.dart';
import 'package:expense_tracker/src/features/entries/forms/composer_state.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/compose_sheet.dart';
import '../../../support/places.dart';

void main() {
  late Ledger ledger;
  setUp(() => ledger = demoLedger());

  final asked = DateTime.utc(2026, 9, 30);
  ComposeForm form(WidgetTester tester) =>
      tester.state<ComposerState>(find.byType(Composer)).form;

  testWidgets('every tab starts on the day asked for, also afresh', (
    tester,
  ) async {
    await openSheet(tester, ledger, day: asked);
    for (final tab in ['^收入', '^轉帳', '^投資', '^支出']) {
      await go(tester, [tab]);
      expect(form(tester).date, asked, reason: tab);
    }
    await pressPad(tester, '5');
    await tester.tap(find.byTooltip('全部清掉'));
    await tester.pumpAndSettle();
    expect(form(tester).date, asked);
  });

  testWidgets('another day picked there stays while the tabs change', (
    tester,
  ) async {
    await openSheet(tester, ledger, day: asked);
    await pressPad(tester, '5');
    form(tester).date = ledger.today;
    await go(tester, ['^收入', '^支出']);
    expect((form(tester).amount, form(tester).date), (5, ledger.today));
  });

  for (final (kept, picked, opened) in [
    ('on 今天 comes back for the day asked for', null, asked),
    ('on a day picked keeps that day', _other, _other),
  ]) {
    testWidgets('a form put aside $kept', (tester) async {
      await openSheet(tester, ledger);
      await pressPad(tester, '4 2');
      if (picked != null) form(tester).date = picked;
      await tester.tap(find.byKey(Keys.discard));
      await tester.pumpAndSettle();
      await openSheet(tester, ledger, day: asked);
      expect((form(tester).amount, form(tester).date), (42, opened));
    });
  }
}

final _other = DateTime.utc(2026, 9, 12);
