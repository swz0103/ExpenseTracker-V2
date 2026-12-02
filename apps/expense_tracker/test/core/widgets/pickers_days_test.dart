import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/widgets/pickers_days.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Review 50 7: the day picker dots the days with entries of every month
/// it pages to, not only the one it opens on.
void main() {
  testWidgets('上個月 shows that month\'s dots', (tester) async {
    final asked = <(int, int)>[];
    Set<DateTime> marksOf(int year, int month) {
      asked.add((year, month));
      return {
        if (month == 11) DateTime.utc(year, 11, 3),
        if (month == 10) ...{
          DateTime.utc(year, 10, 10),
          DateTime.utc(year, 10, 20),
        },
      };
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DayChoices(
              selected: DateTime.utc(2026, 11, 25),
              latest: DateTime.utc(2026, 11, 25),
              marksOf: marksOf,
              onPick: (_) {},
            ),
          ),
        ),
      ),
    );
    final dots = find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.constraints == const BoxConstraints.tightFor(width: 4, height: 4),
    );
    expect(dots, findsOneWidget);
    await tester.tap(find.byTooltip(Words.previousMonth));
    await tester.pump();
    expect(dots, findsNWidgets(2));
    expect(asked, contains((2026, 10)));
  });

  testWidgets('days before the earliest cannot be picked, nor the month '
      'before it paged to (review 96 #2)', (tester) async {
    final picked = <DateTime>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DayChoices(
              selected: DateTime.utc(2026, 4, 5),
              earliest: DateTime.utc(2026, 4, 2),
              latest: DateTime.utc(2026, 4, 12),
              onPick: picked.add,
            ),
          ),
        ),
      ),
    );
    // Whether the day [d] of April takes a tap.
    bool open(String d) =>
        tester
            .widget<InkResponse>(
              find.ancestor(
                of: find.text(d),
                matching: find.byType(InkResponse),
              ),
            )
            .onTap !=
        null;
    expect(
      [
        for (final d in ['1', '2', '12', '13']) open(d),
      ],
      [false, true, true, false],
    );
    expect(picked, isEmpty);
    await tester.tap(find.byTooltip(Words.previousMonth));
    await tester.pump();
    expect(find.text('2026 年 4 月'), findsWidgets);
  });
}
