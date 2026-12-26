import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/feature/report_blocks.dart' show ReportHero;

import '../support/fake_reads.dart';

void main() {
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
