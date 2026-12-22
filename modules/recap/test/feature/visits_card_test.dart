import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recap/src/calc/month_flow.dart';
import 'package:ledger_recap/src/calc/recap.dart';
import 'package:ledger_recap/src/feature/visits_card.dart';

import '../support/screen.dart';

void main() {
  Future<void> show(WidgetTester tester, List<int> days) {
    final entries = [
      for (final day in days) spent(day, 120, merchant: '全聯'),
      spent(1, 90, merchant: '燦坤'),
    ];
    final reads = FakeReads(entries);
    return onCard(
      tester,
      VisitsCard(
        scope: scopeOf(reads),
        month: month,
        story: VisitsStory.of(
          MonthFlow.of(entries, today, parentOf: reads.parentOf),
        )!,
      ),
    );
  }

  testWidgets('a stamp a visit with its day, what it came to, when, and the '
      'next', (tester) async {
    await show(tester, [5, 6, 12]);
    expect(find.text('全聯'), findsOneWidget);
    expect(find.text('3 次'), findsOneWidget);
    for (final day in ['9/5', '9/6', '9/12']) {
      expect(find.text(day), findsOneWidget);
    }
    expect(find.text('360'), findsOneWidget);
    expect(find.text('120'), findsOneWidget);
    expect(find.text('週末'), findsOneWidget);
    expect(find.text('燦坤'), findsOneWidget);
    expect(find.text('1 次 · 90'), findsOneWidget);
    expect(find.textContaining('還有'), findsNothing);
  });

  testWidgets('two visits say no habit', (tester) async {
    await show(tester, [5, 6]);
    expect(find.text('常在'), findsNothing);
  });

  testWidgets('past twenty stamps, how many more there were', (tester) async {
    await show(tester, [for (var day = 1; day <= 23; day++) day]);
    expect(find.text('9/20'), findsOneWidget);
    expect(find.text('9/21'), findsNothing);
    expect(find.text('還有 3 次'), findsOneWidget);
    expect(find.text('平日和週末'), findsOneWidget);
  });

  testWidgets('mostly on weekdays', (tester) async {
    await show(tester, [7, 8, 9]);
    expect(find.text('平日'), findsOneWidget);
  });
}
