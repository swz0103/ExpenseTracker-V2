import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/feature/holding_dividend_card.dart';
import 'package:ledger_investments/src/feature/investments_page_book.dart';

import '../support/fake_investments.dart';

/// A holding's 股息 card: what it paid in all, and the gain or loss made
/// on the shares sold, read 賺 or 賠, never as dots (review 146 LOW-5).
void main() {
  Future<void> open(
    WidgetTester tester, {
    required int realized,
    bool hidden = false,
  }) {
    final book = FakeInvestments(hidden: hidden);
    return onScreen(
      tester,
      Scaffold(
        body: HoldingDividendCard(
          book: InvestmentsPageBook(book, FakeFrame(book)),
          total: 4200,
          next: null,
          months: const [7],
          realized: realized,
        ),
      ),
    );
  }

  /// Every line a screen reader says on the card.
  List<String> said(WidgetTester tester) => [
    for (final node
        in find.semantics.byPredicate((n) => n.label.isNotEmpty).evaluate())
      node.label,
  ];

  testWidgets('shown: the total, and 已實現 read 賺 or 賠', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, realized: 1200);
    expect(find.text('4,200'), findsOneWidget);
    expect(find.text('已實現 +1,200'), findsOneWidget);
    expect(said(tester).join('\n'), contains('已實現 賺 1,200 元'));
    await open(tester, realized: -1200);
    expect(said(tester).join('\n'), contains('已實現 賠 1,200 元'));
    semantics.dispose();
  });

  testWidgets('hidden: dots on screen, 金額已隱藏 read, never the dots', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester, realized: 1200, hidden: true);
    expect(find.text('4,200'), findsNothing);
    final words = said(tester).join('\n');
    expect(words, contains('已實現 金額已隱藏'));
    expect(words, isNot(contains('•')));
    semantics.dispose();
  });

  testWidgets('no 已實現 line for a holding never sold', (tester) async {
    await open(tester, realized: 0);
    expect(find.textContaining('已實現'), findsNothing);
  });
}
