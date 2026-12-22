import 'package:design/components.dart';
import 'package:design/theme.dart';
import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/feature/holding_figures.dart';

import '../support/fake_investments.dart';

void main() {
  Future<List<FigureColumn>> open(
    WidgetTester tester,
    Holding held, {
    bool quoted = true,
    List<Entry> entries = const [],
  }) async {
    final book = FakeInvestments(
      holdings: [held],
      entries: entries,
      quotedOn: quoted ? DateTime.utc(2026, 10, 9) : null,
    );
    await onScreen(
      tester,
      HoldingFigures(
        book: pageBook(book),
        held: held,
        average: held.cost / held.shares,
        quoted: quoted,
      ),
    );
    return tester.widget<FigureColumns>(find.byType(FigureColumns)).items;
  }

  const lost = Holding(
    '2330',
    '台積電',
    shares: 300,
    price: 400,
    cost: 150100,
    change: -500,
  );

  testWidgets('a losing holding: its loss in green with ▼, the average cost '
      'to the cent, today only once quoted', (tester) async {
    for (final quoted in [true, false]) {
      final [worth, gain, cost] = await open(tester, lost, quoted: quoted);
      expect(worth.value, '120,000');
      expect(
        [for (final l in worth.lines) l.text],
        ['300 股', if (quoted) '今天 −500'],
      );
      // 30,100 of 150,100.
      expect((gain.value, gain.color), ('−30,100', AppColors.fall));
      expect(gain.lines.single, (text: '▼\u00A020.1%', spoken: '賠 20.1%'));
      // 150,100 over 300 shares.
      expect((cost.value, cost.spoken), ('500.33', '500.33 元'));
    }
  });

  testWidgets('a holding with a yearly rate names it; at its cost, neither '
      'arrow nor colour', (tester) async {
    final even = lost.copyWith(cost: 120000);
    final [_, gain, _] = await open(
      tester,
      even,
      entries: [
        trade(
          'b',
          EntryType.buy,
          DateTime.utc(2025, 10, 9),
          100000,
          shares: 300,
        ),
      ],
    );
    expect((gain.value, gain.color), ('0', null));
    expect([for (final l in gain.lines) l.text], ['0.0%', '年化 +20.0%']);
  });
}
