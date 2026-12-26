import 'dart:ui' show Tristate;

import 'package:design/keys.dart';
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

    /// The days of [month] dotted on the page shown.
    List<int> dotted(int month) => [
      for (var d = 1; d <= 31; d++)
        if (find
            .byKey(Keys.dayMark(DateTime.utc(2026, month, d)))
            .evaluate()
            .isNotEmpty)
          d,
    ];
    expect(dotted(11), [3]);
    await tester.tap(find.byTooltip(Words.previousMonth));
    await tester.pump();
    expect(dotted(10), [10, 20]);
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
    expect(find.text('2026 年 4 月'), findsOneWidget);
  });

  testWidgets('今天, 昨天 and 前天 before the earliest day cannot be '
      'picked either', (tester) async {
    final picked = <DateTime>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DayChoices(
              selected: DateTime.utc(2026, 4, 12),
              today: DateTime.utc(2026, 4, 12),
              earliest: DateTime.utc(2026, 4, 11),
              latest: DateTime.utc(2026, 4, 12),
              onPick: picked.add,
            ),
          ),
        ),
      ),
    );
    // Whether the quick day [name] takes a tap.
    bool open(String name) =>
        tester
            .widget<InkWell>(
              find.ancestor(
                of: find.text(name),
                matching: find.byType(InkWell),
              ),
            )
            .onTap !=
        null;
    expect([open('今天'), open('昨天'), open('前天')], [true, true, false]);
    expect(picked, isEmpty);
  });

  testWidgets('a day is read out as its whole date, chosen or not, and '
      'whether it can be', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DayChoices(
              selected: DateTime.utc(2026, 4, 5),
              earliest: DateTime.utc(2026, 4, 2),
              latest: DateTime.utc(2026, 4, 12),
              onPick: (_) {},
            ),
          ),
        ),
      ),
    );
    final chosen = tester
        .getSemantics(find.bySemanticsLabel('2026/4/5 週日'))
        .getSemanticsData()
        .flagsCollection;
    expect(chosen.isSelected, Tristate.isTrue);
    expect(chosen.isEnabled, Tristate.isTrue);
    final before = tester
        .getSemantics(find.bySemanticsLabel('2026/4/1 週三'))
        .getSemanticsData()
        .flagsCollection;
    expect(before.isSelected, Tristate.isFalse);
    expect(before.isEnabled, Tristate.isFalse);
    semantics.dispose();
  });
}
