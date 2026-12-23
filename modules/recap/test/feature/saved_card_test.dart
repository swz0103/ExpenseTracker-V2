import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_recap/src/calc/recap.dart';
import 'package:ledger_recap/src/feature/jar.dart';
import 'package:ledger_recap/src/feature/saved_card.dart';

import '../support/screen.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    List<Entry> entries, {
    bool hidden = false,
  }) {
    final reads = FakeReads(entries);
    return onCard(
      tester,
      SavedCard(
        scope: scopeOf(reads, hidden: hidden),
        month: month,
        story: recapOf(reads, month, today).first as SavedStory,
      ),
    );
  }

  testWidgets('what was left, the jar beside last month, the days kept', (
    tester,
  ) async {
    await show(tester, [
      earned(1000),
      spent(3, 700),
      earned(1000, month: 8),
      spent(3, 500, month: 8),
    ]);
    expect(find.text('9 月存下'), findsOneWidget);
    expect(find.text('300'), findsOneWidget);
    expect(find.text('收入 1,000 · 支出 700'), findsOneWidget);
    expect(find.text('30%'), findsOneWidget);
    expect(find.text('上月 50%'), findsOneWidget);
    expect(find.text('記了 2 / 30 天'), findsOneWidget);
    final jar = tester.widget<Jar>(find.byType(Jar));
    expect((jar.share, jar.before), (0.3, 0.5));
  });

  testWidgets('a month that spent more says how much more; one with no '
      'income has no share, nor has the month before', (tester) async {
    await show(tester, [spent(3, 700)]);
    expect(find.text('9 月多花了'), findsOneWidget);
    expect(find.text('700'), findsOneWidget);
    expect(find.text('這個月沒有收入'), findsOneWidget);
    expect(find.textContaining('上月'), findsNothing);
    expect(tester.widget<Jar>(find.byType(Jar)).before, isNull);
  });

  testWidgets('with amounts hidden the shares stay, the amounts do not', (
    tester,
  ) async {
    await show(tester, [earned(1000), spent(3, 700)], hidden: true);
    expect(find.text('30%'), findsOneWidget);
    expect(find.textContaining('300'), findsNothing);
    expect(find.textContaining('1,000'), findsNothing);
  });
}
