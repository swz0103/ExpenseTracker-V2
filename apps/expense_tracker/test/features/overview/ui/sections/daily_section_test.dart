import 'package:design/components.dart';
import 'package:design/controls.dart';
import 'package:design/display/date.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/features/entries/ui/entries_page.dart';
import 'package:expense_tracker/src/features/overview/ui/sections/daily_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
