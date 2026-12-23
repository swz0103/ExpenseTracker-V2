import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_recap/src/calc/month_flow.dart';
import 'package:ledger_recap/src/calc/recap.dart';
import 'package:ledger_recap/src/feature/versus_card.dart';

import '../support/screen.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    Map<String, int> now,
    Map<String, int> before, {
    bool hidden = false,
  }) {
    List<Entry> of(Map<String, int> costs, int month) => [
      for (final MapEntry(:key, :value) in costs.entries)
        spent(3, value, month: month, category: key),
    ];
    final reads = FakeReads(const []);
    MonthFlow flow(List<Entry> entries) =>
        MonthFlow.of(entries, today, parentOf: reads.parentOf);
    return onCard(
      tester,
      VersusCard(
        scope: scopeOf(reads, hidden: hidden),
        month: month,
        story: VersusStory.of(flow(of(now, 9)), flow(of(before, 8)))!,
      ),
    );
  }

  testWidgets('less than last month, with the sum that takes one to the '
      'other', (tester) async {
    await show(tester, {'甲': 100, '乙': 80}, {'甲': 400, '乙': 50});
    expect(find.text('少花了'), findsOneWidget);
    expect(find.text('270'), findsOneWidget);
    for (final term in ['上月 450', '− 300', '＋ 30', '＝ 這月 180']) {
      expect(find.text(term), findsOneWidget);
    }
    final semantics = tester.ensureSemantics();
    await tester.pump();
    expect(
      find.bySemanticsLabel(RegExp('^上月 .*450.*，省下 .*300.*，這月 .*180')),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('the one purchase behind a rise is told under it', (
    tester,
  ) async {
    final reads = FakeReads(const []);
    MonthFlow flow(List<Entry> entries) =>
        MonthFlow.of(entries, today, parentOf: reads.parentOf);
    await onCard(
      tester,
      VersusCard(
        scope: scopeOf(reads),
        month: month,
        story: VersusStory.of(
          flow([spent(3, 7000, merchant: '燦坤')]),
          flow([spent(3, 50, month: 8)]),
        )!,
      ),
    );
    expect(find.text('燦坤 一次 7,000'), findsOneWidget);
  });

  testWidgets('a side with nothing in it is not shown', (tester) async {
    await show(tester, {'甲': 500}, {'甲': 400});
    expect(find.text('多花了'), findsOneWidget);
    expect(find.text('多花的'), findsOneWidget);
    expect(find.text('省下來的'), findsNothing);
    expect(find.textContaining('−'), findsNothing);
    await show(tester, {'甲': 100}, {'甲': 400});
    expect(find.text('省下來的'), findsOneWidget);
    expect(find.text('多花的'), findsNothing);
  });

  testWidgets('the same in all, though not by category', (tester) async {
    await show(tester, {'甲': 100, '乙': 80}, {'甲': 80, '乙': 100});
    expect(find.text('花得一樣多'), findsOneWidget);
  });

  testWidgets('four are named; of five, three and the other two as one', (
    tester,
  ) async {
    final five = {'甲': 500, '乙': 400, '丙': 300, '丁': 20, '戊': 10};
    await show(tester, {'己': 1, ...five}..remove('戊'), {'己': 1});
    expect(find.text('丁'), findsOneWidget);
    expect(find.textContaining('其他'), findsNothing);
    await show(tester, {'己': 1, ...five}, {'己': 1});
    expect(find.text('丙'), findsOneWidget);
    expect(find.text('丁'), findsNothing);
    expect(find.text('其他 2 類'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
  });

  testWidgets('with amounts hidden, not one is shown', (tester) async {
    await show(tester, {'甲': 512}, {'甲': 400}, hidden: true);
    expect(find.text('甲'), findsOneWidget);
    for (final amount in ['112', '512', '400']) {
      expect(find.textContaining(amount), findsNothing);
    }
  });
}
