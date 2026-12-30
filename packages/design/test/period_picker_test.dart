import 'package:design/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<List<Object?>> opened(
    WidgetTester tester,
    Future<Object?> Function(BuildContext context) open,
  ) async {
    final picked = <Object?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => picked.add(await open(context)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return picked;
  }

  testWidgets('the parts of a year, one that may not be picked faint', (
    tester,
  ) async {
    final picked = await opened(
      tester,
      (context) => pickPart(
        context,
        chosen: 1,
        year: 2026,
        firstYear: 2026,
        lastYear: 2026,
        columns: 2,
        parts: (year) => [('第 1 季', 1, true), ('第 2 季', 2, false)],
      ),
    );
    // A year alone is named, not a choice.
    expect(find.text('2026 年'), findsOneWidget);
    expect(find.byType(ChoicePill), findsNothing);
    await tester.tap(find.text('第 2 季'));
    await tester.pumpAndSettle();
    expect(picked, isEmpty);
    await tester.tap(find.text('第 1 季'));
    await tester.pumpAndSettle();
    expect(picked, [1]);
  });

  testWidgets('the years, the latest first', (tester) async {
    final picked = await opened(
      tester,
      (context) => pickYear(context, chosen: 2026, first: 2024, last: 2026),
    );
    final cards = tester.widgetList<PeriodCard>(find.byType(PeriodCard));
    expect(
      [for (final card in cards) card.label],
      ['2026 年', '2025 年', '2024 年'],
    );
    await tester.tap(find.text('2025 年'));
    await tester.pumpAndSettle();
    expect(picked, [2025]);
  });

  testWidgets('a long row of years opens at the one shown', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: YearRow(
                year: 2026,
                first: 2010,
                last: 2026,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final row = tester.getRect(find.byType(YearRow));
    final shown = tester.getRect(find.text('2026 年'));
    expect(shown.right, lessThanOrEqualTo(row.right));
  });

  testWidgets('a period that cannot be picked still reads', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PeriodCard('12 月', chosen: false, onTap: null)),
      ),
    );
    final words = tester.widget<Text>(find.text('12 月'));
    final ground = tester.widget<Material>(
      find.descendant(
        of: find.byType(PeriodCard),
        matching: find.byType(Material),
      ),
    );
    expect(
      contrastOf(words.style!.color!, ground.color!),
      greaterThanOrEqualTo(4.5),
    );
  });
}
