import 'package:design/type.dart' show wordsLaidOut;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/feature/report_blocks.dart'
    show CategoryBlock, ReportHero;
import 'package:ledger_reports/src/model/report_reads.dart';

import '../support/fake_reads.dart';

/// Review 47 3: a category block is read with what was spent and how it
/// compares with last year, not only its share.
void main() {
  Future<void> show(WidgetTester tester, {int? change, double width = 160}) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: width,
              height: 120,
              child: CategoryBlock(
                book: bookOf(FakeReads(const [], today: DateTime.utc(2026))),
                category: const ReportCategory('飲食', 'food', 0xFF5C9A83),
                amount: 8800,
                share: 40,
                change: change,
                large: true,
                onTap: () {},
              ),
            ),
          ),
        ),
      );

  testWidgets('its amount and the change against last year are read', (
    tester,
  ) async {
    await show(tester, change: 5);
    expect(
      find.bySemanticsLabel('飲食 40%，支出 8,800 元，較去年同期多 5%'),
      findsOneWidget,
    );
    await show(tester, change: -12);
    expect(
      find.bySemanticsLabel('飲食 40%，支出 8,800 元，較去年同期少 12%'),
      findsOneWidget,
    );
    await show(tester);
    expect(find.bySemanticsLabel('飲食 40%，支出 8,800 元'), findsOneWidget);
  });

  // Review 155 R155-9: the change's width is the design system's
  // (wordsWidth, unscaled as the change is drawn), measured once and kept:
  // a block built again measures nothing.
  testWidgets('R155-9: a block built again measures its change no more', (
    tester,
  ) async {
    await show(tester, change: 12);
    final first = wordsLaidOut;
    // Another change is measured once, by the design system's measure.
    await show(tester, change: 13);
    expect(find.text('▲ 13%'), findsOneWidget);
    expect(wordsLaidOut, first + 1);
    await show(tester, change: 13, width: 170);
    await show(tester, change: 13);
    expect(wordsLaidOut, first + 1);
  });

  // R111-4: on a narrow block a change of millions of per cent, as a
  // large book has against a small last year, does not fit beside the
  // icon: it goes under it, whole, and nothing overflows.
  testWidgets('a wide change goes under the icon on a narrow block', (
    tester,
  ) async {
    await show(tester, change: 3824517, width: 150);
    expect(tester.takeException(), isNull);
    final change = tester.getRect(find.text('▲ 3824517%'));
    final icon = tester.getRect(
      find.byWidgetPredicate((w) => w.runtimeType.toString() == 'SquareIcon'),
    );
    expect(change.top, greaterThanOrEqualTo(icon.bottom));
    expect(change.right, lessThanOrEqualTo(150));
    // Review 146 MED-2: wider than the block itself, it is left out, not
    // run past the block's edge (it is said with the block all the same).
    await show(tester, change: 3824517, width: 96);
    expect(tester.takeException(), isNull);
    expect(find.text('▲ 3824517%'), findsNothing);
    // Beside it while it fits.
    await show(tester, change: 5);
    expect(
      tester.getRect(find.text('▲ 5%')).top,
      lessThan(
        tester
            .getRect(
              find.byWidgetPredicate(
                (w) => w.runtimeType.toString() == 'SquareIcon',
              ),
            )
            .bottom,
      ),
    );
  });

  // Review 132, MED-2: the main card's 結餘 of a large book, nine digits
  // with its sign, was a plain Text in a Wrap, and was broken in two on
  // a small phone with large text. Now one line, shrunk to fit, never
  // below six tenths (review 140, R140-4). The test's square glyphs are
  // half as wide again as the app's: at 200% the figure needs 0.55 of
  // 480, so it is given 560 there (0.64); the app's own font is checked
  // at 320 dp and 200% (layout_large_amounts_small_test).
  for (final (text, room) in [(1.3, 480.0), (1.5, 480.0), (2.0, 560.0)]) {
    testWidgets('結餘 -311,985,413 stays on one line at ${text * 100}%', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(text)),
            child: Scaffold(
              body: SizedBox(
                width: room,
                child: ReportHero(
                  book: bookOf(FakeReads(const [], today: DateTime.utc(2026))),
                  income: 588314632,
                  expense: 900300045,
                  dividends: 0,
                  lastExpense: 0,
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final kept = find.textContaining('311,985,413');
      final paragraph = tester.renderObject<RenderParagraph>(kept.first);
      // One line: as tall as a line, laid out wide enough for it all.
      expect(
        paragraph.size.height,
        lessThan(paragraph.preferredLineHeight * 1.5),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(
        paragraph.getTransformTo(null).entry(0, 0),
        greaterThanOrEqualTo(0.6),
      );
      expect(tester.getRect(kept.first).right, lessThanOrEqualTo(room + 0.5));
    });
  }
}
