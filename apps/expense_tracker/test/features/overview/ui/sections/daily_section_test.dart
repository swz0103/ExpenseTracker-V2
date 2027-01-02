import 'package:design/components.dart';
import 'package:design/controls.dart';
import 'package:design/keys.dart';
import 'package:design/display/date.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/ui/entries_page.dart';
import 'package:expense_tracker/src/features/overview/ui/sections/daily_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/compose_sheet.dart';
import '../../../../support/places.dart';

/// 首頁's 今天 (2026-12-21): the week, the chosen day's records on a
/// line as 紀錄 lists them, and 全部 to 紀錄.
void main() {
  setUpAll(loadFonts);

  Finder inToday(Finder matching) =>
      find.descendant(of: find.byType(DailySection), matching: matching);

  testWidgets("today's records, each a row on the line", (tester) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, height: 2400, book: ledger);
    final day = ledger.entries.onDay(ledger.today);
    expect(day, isNotEmpty);
    expect(inToday(find.text(Words.today)), findsOneWidget);
    expect(inToday(find.byType(TimelineRecord)), findsNWidgets(day.length));
  });

  testWidgets('全部 goes to 紀錄', (tester) async {
    await show(tester, 360, 1, height: 2400);
    await tester.tap(inToday(find.byType(SmallLink)));
    await tester.pumpAndSettle();
    expect(find.byType(EntriesPage), findsOneWidget);
  });

  testWidgets('a screen reader goes a week back and forth by its actions', (
    tester,
  ) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, height: 2400, book: ledger);
    Map<CustomSemanticsAction, VoidCallback> actions() => tester
        .widget<Semantics>(
          inToday(
            find.byWidgetPredicate(
              (w) =>
                  w is Semantics && w.properties.customSemanticsActions != null,
            ),
          ).first,
        )
        .properties
        .customSemanticsActions!;
    String label(Map<CustomSemanticsAction, VoidCallback> all) =>
        all.keys.map((a) => a.label).join('、');
    // This week: no week after it.
    expect(label(actions()), '上一週');
    actions().values.first();
    await tester.pumpAndSettle();
    final weekAgo = ledger.today.subtract(const Duration(days: 7));
    expect(inToday(find.text(formatMMMEd(weekAgo))), findsOneWidget);
    expect(label(actions()), '上一週、下一週');
  });

  testWidgets('a record written today joins the list, read out by a '
      'screen reader too', (tester) async {
    final semantics = tester.ensureSemantics();
    final ledger = demoLedger();
    await show(tester, 360, 1, height: 2400, book: ledger);
    final before = ledger.entries.onDay(ledger.today).length;
    ledger.entryCommands.add(
      Entry(
        id: 'new',
        date: ledger.today,
        type: EntryType.expense,
        amount: 50,
        account: ledger.accounts.main,
        category: ledger.categories.forEntries(income: false).first.name,
      ),
    );
    await tester.pumpAndSettle();
    expect(inToday(find.byType(TimelineRecord)), findsNWidgets(before + 1));
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('a record saved from 記一筆 over 首頁 joins 今天 with a '
      'screen reader on', (tester) async {
    final semantics = tester.ensureSemantics();
    final ledger = demoLedger();
    await show(tester, 360, 1, height: 800, book: ledger);
    final before = ledger.entries.onDay(ledger.today).length;
    await go(tester, ['~記一筆']);
    await tester.tap(find.byTooltip(Words.amount));
    await tester.pumpAndSettle();
    for (final key in ['5', '0', Words.done]) {
      await tester.tap(find.byKey(Keys.calc(key)));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(Keys.save));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(ledger.entries.onDay(ledger.today), hasLength(before + 1));
    semantics.dispose();
  });

  testWidgets('＋ 記一筆 under a day without records is for that day, on '
      'every tab of the form', (tester) async {
    final ledger = demoLedger();
    // The week before today's, 10/4.
    final day = DateTime.utc(2026, 9, 30);
    for (final e in [...ledger.entries.onDay(day)]) {
      ledger.entryCommands.remove(e.id);
    }
    final before = ledger.entries.length;
    await show(tester, 360, 1, height: 2400, book: ledger);
    await tester.fling(inToday(find.text('三')), const Offset(200, 0), 1500);
    await tester.pumpAndSettle();
    await go(tester, [formatMMMEd(day)]);
    await tester.tap(inToday(find.text('＋ 記一筆')));
    await tester.pumpAndSettle();
    await go(tester, ['^收入']);
    await pressPad(tester, '7 7');
    await pressSave(tester);
    final made = ledger.entries.all.skip(before).single;
    expect((made.type, made.date), (EntryType.income, day));
  });
}
