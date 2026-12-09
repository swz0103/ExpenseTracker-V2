import 'package:design/components.dart';
import 'package:design/type.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// A row's words with large text (A11Y-01): [OneLine] and [WholeText]
/// cut a name short at the standard sizes where there is no room, and
/// with [largeText] put it on more lines instead, never 「飲…」.
void main() {
  Future<RenderParagraph> lay(
    WidgetTester tester,
    Widget words, {
    required double text,
  }) async {
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(text)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: SizedBox(width: 60, child: words)),
        ),
      ),
    );
    return tester.renderObject<RenderParagraph>(find.byType(RichText));
  }

  const name = '飲食日常與居家生活';
  const style = TextStyle(fontSize: TextSize.body);

  for (final (what, words) in [
    ('OneLine', const OneLine(name, style: style)),
    ('WholeText', const WholeText(name, style: style)),
  ]) {
    testWidgets('$what: cut short at 100%, whole on more lines at 150%', (
      tester,
    ) async {
      final standard = await lay(tester, words, text: 1);
      expect(standard.didExceedMaxLines, isTrue);

      final large = await lay(tester, words, text: 1.5);
      expect(large.didExceedMaxLines, isFalse);
      expect(large.size.width, lessThanOrEqualTo(60));
      // More than one line, laid out to its full height.
      expect(large.size.height, greaterThan(TextSize.body * 1.5 * 1.5));
    });
  }

  testWidgets('OneLine shrinks a little before it wraps', (tester) async {
    // A tenth too wide: shrunk to fit on its line, not broken.
    final paragraph = await lay(
      tester,
      const OneLine('123', style: style),
      text: 1.5,
    );
    final drawn = paragraph.getTransformTo(null).getMaxScaleOnAxis();
    final lines = paragraph.size.height / (TextSize.body * 1.5);
    expect(lines, lessThan(1.6), reason: 'one line');
    expect(drawn, lessThanOrEqualTo(1));
  });

  testWidgets('OneLine shrinks a figure past least, to six tenths', (
    tester,
  ) async {
    // Half as wide again as its room: two thirds, on one line.
    final paragraph = await lay(
      tester,
      const OneLine('123', style: style),
      text: 2,
    );
    final drawn = paragraph.getTransformTo(null).entry(0, 0);
    final lines = paragraph.size.height / (TextSize.body * 2);
    expect(lines, lessThan(1.6), reason: 'one line');
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(drawn, inInclusiveRange(0.6, 0.75));
  });

  /// The lines [range] of [paragraph] is drawn on, by where each
  /// character's middle sits: glyph boxes of one line overlap the next
  /// with the app's fonts, their middles do not.
  int linesOf(RenderParagraph paragraph, TextRange range) {
    final middles = <double>[];
    for (var i = range.start; i < range.end; i++) {
      for (final b in paragraph.getBoxesForSelection(
        TextSelection(baseOffset: i, extentOffset: i + 1),
      )) {
        middles.add((b.top + b.bottom) / 2);
      }
    }
    middles.sort();
    var lines = middles.isEmpty ? 0 : 1;
    for (var i = 1; i < middles.length; i++) {
      if (middles[i] - middles[i - 1] > paragraph.preferredLineHeight / 2) {
        lines++;
      }
    }
    return lines;
  }

  Future<RenderParagraph> layIn(
    WidgetTester tester,
    Widget words, {
    required double text,
    double width = 90,
  }) async {
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(text)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(width: width, child: words),
          ),
        ),
      ),
    );
    return tester.renderObject<RenderParagraph>(find.byType(RichText));
  }

  // Review 128, HIGH-1: each of these split mid-figure at large text.
  for (final words in [
    '\u22121,250',
    '+52,000',
    '\u22121,250,000',
    'USD 1,250.00',
    '\u2212NT\$1,250',
    '52.5%',
    '餘額 177,641',
    '原借 400,000',
    '買進 2025/3/12',
    '每年 3/15 · 日常銀行',
    '100 股',
  ]) {
    for (final text in [1.5, 2.0]) {
      for (final (what, widget) in [
        ('OneLine', OneLine(words, style: style)),
        ('WholeText', WholeText(words, style: style)),
      ]) {
        testWidgets('$what keeps 「$words」 whole at ${text * 100}%', (
          tester,
        ) async {
          final paragraph = await layIn(tester, widget, text: text);
          final drawn = paragraph.text.toPlainText();
          expect(drawn.length, words.length);
          final runs = Unbroken.runs(words);
          expect(runs, isNotEmpty);
          for (final run in runs) {
            expect(
              linesOf(paragraph, run),
              1,
              reason: '「${run.textInside(words)}」 broken across lines',
            );
          }
          // Inside its room, through the scale.
          final box = paragraph.getTransformTo(null);
          final right = MatrixUtils.transformPoint(
            box,
            Offset(paragraph.size.width, 0),
          );
          final left = MatrixUtils.transformPoint(box, Offset.zero);
          expect(right.dx - left.dx, lessThanOrEqualTo(90.5));
        });
      }
    }
  }

  test(
    'the runs never broken: a figure with its sign and currency, a date',
    () {
      String found(String words) =>
          Unbroken.runs(words).map((r) => r.textInside(words)).join('|');
      expect(found('餘額 177,641'), '177,641');
      expect(found('USD 1,250.00'), 'USD 1,250.00');
      expect(found('\u2212NT\$1,250'), '\u2212NT\$1,250');
      expect(found('-286,975,673'), '-286,975,673');
      expect(found('買進 2025/3/12，共 3 筆。'), '2025/3/12|3');
      expect(found('結餘率 52.5%'), '52.5%');
      expect(found('飲食日常'), '');
    },
  );

  testWidgets('a space inside a figure does not break; it is read as typed', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final paragraph = await layIn(
      tester,
      const OneLine('USD 1,250.00', style: style),
      text: 2,
    );
    expect(paragraph.text.toPlainText(), 'USD\u00a01,250.00');
    expect(find.bySemanticsLabel('USD 1,250.00'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('WholeText with large text is not cut by a one-line style '
      'above it (review 128, LOW-2)', (tester) async {
    final paragraph = await layIn(
      tester,
      const DefaultTextStyle(
        style: style,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        child: WholeText(name, style: style),
      ),
      text: 2,
      width: 60,
    );
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(paragraph.softWrap, isTrue);
    expect(paragraph.overflow, TextOverflow.visible);
    expect(paragraph.size.height, greaterThan(TextSize.body * 2 * 1.5));
  });

  testWidgets('at 100% a figure is cut, never measured or wrapped', (
    tester,
  ) async {
    final paragraph = await layIn(
      tester,
      const OneLine('\u22121,250,000,000', style: style),
      text: 1,
      width: 40,
    );
    expect(paragraph.maxLines, 1);
    expect(paragraph.softWrap, isFalse);
    expect(paragraph.didExceedMaxLines, isTrue);
  });

  testWidgets('largeText is 150% and more', (tester) async {
    late BuildContext seen;
    for (final (text, large) in [(1.0, false), (1.3, false), (1.5, true)]) {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(text)),
          child: Builder(
            builder: (context) {
              seen = context;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(largeText(seen), large, reason: '$text');
    }
  });
}
