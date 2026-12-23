import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_recap/src/calc/month_flow.dart';
import 'package:ledger_recap/src/calc/recap.dart';
import 'package:ledger_recap/src/feature/most_card.dart';
import 'package:ledger_recap/src/feature/story_card.dart';

import '../support/screen.dart';

void main() {
  Future<void> show(WidgetTester tester, List<Entry> entries) {
    final reads = FakeReads(entries);
    return onCard(
      tester,
      MostCard(
        scope: scopeOf(reads),
        month: month,
        story: MostStory.of(
          MonthFlow.of(entries, today, parentOf: reads.parentOf),
        )!,
      ),
    );
  }

  test('a bowl a lunch, or one for several, at most fifty', () {
    expect(bowlsFor(1), (bowls: 1, each: 1));
    expect(bowlsFor(50), (bowls: 50, each: 1));
    expect(bowlsFor(51), (bowls: 26, each: 2));
    expect(bowlsFor(101), (bowls: 20, each: 5));
    expect(bowlsFor(251), (bowls: 25, each: 10));
    expect(bowlsFor(501), (bowls: 25, each: 20));
    for (var lunches = 1; lunches < 20000; lunches++) {
      final (:bowls, :each) = bowlsFor(lunches);
      expect(bowls, inInclusiveRange(1, 50), reason: '$lunches');
      expect((bowls * each - lunches).abs(), lessThanOrEqualTo(each / 2));
    }
  });

  testWidgets('the most as lunches, then the next ones', (tester) async {
    await show(tester, [
      spent(1, 6000, category: '房租'),
      for (final day in [2, 3, 4]) spent(day, 100, note: '午餐'),
      spent(5, 90, category: '交通'),
    ]);
    expect(find.text('房租'), findsOneWidget);
    expect(find.text('6,000'), findsOneWidget);
    expect(find.text('大約 60 頓午餐'), findsOneWidget);
    expect(find.text('一碗代表 2 頓 · 這個月的午餐平均一頓 100'), findsOneWidget);
    expect(
      tester.widgetList<SmallCard>(find.byType(SmallCard)).map((c) => c.title),
      ['飲食', '交通'],
    );
    // Thirty bowls, and the mark of each of the next.
    expect(find.byType(GlyphIcon), findsAtLeast(32));
    // Ten to a row, and the eleventh under the first.
    final bowls = find.descendant(
      of: find.byType(GroupBox),
      matching: find.byType(GlyphIcon),
    );
    expect(bowls, findsNWidgets(30));
    Offset at(int i) => tester.getTopLeft(bowls.at(i));
    expect(at(9).dy, at(0).dy);
    expect((at(10).dx, at(10).dy > at(0).dy), (at(0).dx, true));
  });

  testWidgets('with no lunches to go by, as its part of a hundred', (
    tester,
  ) async {
    await show(tester, [
      spent(1, 300, category: '房租'),
      spent(1, 100, category: '交通'),
    ]);
    expect(find.text('每花 100 元，有 75 元在這裡'), findsOneWidget);
    expect(find.textContaining('午餐'), findsNothing);
    await show(tester, [spent(1, 300)]);
    expect(find.text('接著是'), findsNothing);
  });
}
