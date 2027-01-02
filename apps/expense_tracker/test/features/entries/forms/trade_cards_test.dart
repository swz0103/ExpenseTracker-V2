import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/features/entries/forms/trade_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// The signs between a trade's figures carry meaning, so they are drawn in
/// hint, which reads at 4.5:1, not faint.
void main() {
  Widget row() => const SettlementRow(
    sell: true,
    amount: 90000,
    fee: 76,
    suggestedFee: 76,
    tax: 270,
    suggestedTax: 270,
    onAmount: null,
    onFee: null,
    onTax: null,
  );

  testWidgets('the signs of a sale\'s settlement are in hint', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: row())));
    for (final sign in tester.widgetList<Text>(find.text('−'))) {
      expect(sign.style!.color, AppColors.hint);
    }
    expect(find.text('−'), findsNWidgets(2));
  });

  for (final (text, lines) in [(1.0, 1), (2.0, 3)]) {
    testWidgets('a sale\'s sums take $lines line(s) at ${text}x text, each '
        'figure and name to be read', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: text,
            maxScaleFactor: text,
            // As far from the edges as the form sets it.
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.s5),
                child: row(),
              ),
            ),
          ),
        ),
      );
      final rows = <int>{};
      for (final figure in ['90,000', '76', '270']) {
        final box = tester.renderObject<RenderBox>(find.text(figure));
        final shown = MatrixUtils.transformRect(
          box.getTransformTo(null),
          Offset.zero & box.size,
        );
        // Shrunk to fit, but to no less than six tenths of its size.
        expect(shown.height, greaterThan(box.size.height * 0.6));
        // One shrunk sits a pixel off its neighbours; a row is far more.
        rows.add((shown.center.dy / 8).round());
      }
      expect(rows, hasLength(lines));
      // Nor is a name cut short: 手續費（試算） in a third of the width.
      for (final name in tester.renderObjectList<RenderParagraph>(
        find.textContaining('（試算）', findRichText: true),
      )) {
        expect(name.didExceedMaxLines, isFalse);
      }
    });
  }
}
