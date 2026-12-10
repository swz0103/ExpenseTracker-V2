import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/features/overview/ui/sections/market_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/places.dart';

/// 總覽's 投資行情: red is spending's colour on the page as well as a
/// rise's (紅漲綠跌, D165), so a move carries ▲ 漲 or ▼ 跌 on screen and is
/// read 漲 or 跌, never 正 or 負 (UX-06, UX-09).
void main() {
  setUpAll(loadFonts);

  testWidgets('UX-09: 當日損益 and each holding say rise or fall in signs '
      'and words', (tester) async {
    final ledger = demoLedger();
    final change = ledger.holdings.dayChange;
    expect(change, isNot(0));
    final semantics = tester.ensureSemantics();
    await show(tester, 360, 1, book: ledger);
    // The arrow on the figure, the word under it.
    expect(find.textContaining(change > 0 ? '▲ ' : '▼ '), findsWidgets);
    expect(find.textContaining(change > 0 ? '當日漲 ' : '當日跌 '), findsOneWidget);
    // Each holding's move: an arrow, no bare sign.
    Finder inSection(Finder f) =>
        find.descendant(of: find.byType(MarketSection), matching: f);
    expect(inSection(find.textContaining(RegExp(r'^[▲▼] \d'))), findsWidgets);
    expect(inSection(find.textContaining(RegExp(r'^[+−]\d'))), findsNothing);
    final labels = [
      for (final node
          in find.semantics.byPredicate((n) => n.label.isNotEmpty).evaluate())
        node.label,
    ];
    final said = labels.where((l) => l.contains('當日損益')).join('\n');
    expect(said, contains(change > 0 ? '漲 ' : '跌 '));
    for (final label in labels) {
      expect(label, isNot(matches(RegExp(r'(^|\s)[正負] \d'))), reason: label);
    }
    semantics.dispose();
  });

  testWidgets('UX-09: with amounts hidden the move is dots alone', (
    tester,
  ) async {
    final ledger = demoLedger()..amounts.toggle();
    await show(tester, 360, 1, book: ledger);
    expect(find.textContaining(RegExp(r'^[▲▼] ')), findsNothing);
    expect(find.byType(Scaffold), findsWidgets);
  });
}
