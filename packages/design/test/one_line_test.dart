import 'dart:math' as math;

import 'package:design/components.dart';
import 'package:design/page_zoom.dart';
import 'package:design/type.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// A row's words with large text: [OneLine] and [WholeText]
/// cut a name short at the standard sizes where there is no room, and
/// with [grownText] put it on more lines instead, never 「飲…」.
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

  // The one step a phone offers past the standard size is enough: a page
  // that grew by it is as narrow as a smaller phone's.
  for (final (what, words) in [
    ('OneLine', const OneLine(name, style: style)),
    ('WholeText', const WholeText(name, style: style)),
  ]) {
    testWidgets('$what: never cut short once the text is any larger', (
      tester,
    ) async {
      final grown = await lay(tester, words, text: 1.15);
      expect(grown.didExceedMaxLines, isFalse);
      expect(grown.size.height, greaterThan(TextSize.body * 1.15 * 1.5));
    });
  }

  /// [words] in 60 dp of a page drawn [zoom] times larger for a phone at
  /// [text]: how far they are shrunk there, and their lines.
  Future<(double, int)> onPage(
    WidgetTester tester,
    Widget words, {
    required double text,
    required double zoom,
    double room = 60,
  }) async {
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: Size(400 / zoom, 800),
          textScaler: ZoomedText(TextScaler.linear(text), zoom),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(width: room, child: words),
          ),
        ),
      ),
    );
    final box = tester.renderObject<RenderParagraph>(find.byType(RichText));
    final lines = box
        .getBoxesForSelection(
          TextSelection(
            baseOffset: 0,
            extentOffset: box.text.toPlainText().length,
          ),
        )
        .map((b) => b.top.round())
        .toSet();
    return (box.getTransformTo(null).entry(0, 0), lines.length);
  }

  testWidgets('a name a little too long is drawn smaller before it goes onto a '
      'second line, to no smaller than on a page that did not grow', (
    tester,
  ) async {
    // Four letters of 15 dp and a room for 2.8 of them: seven tenths.
    const four = '飲食日常';
    const room = TextSize.body * 2.8;
    for (final words in const [
      OneLine(four, style: style),
      WholeText(four, style: style),
    ]) {
      final (shrunk, lines) = await onPage(
        tester,
        words,
        text: 1.25,
        zoom: 1.25,
        room: room,
      );
      expect(lines, 1, reason: '$words');
      expect(shrunk, closeTo(0.7, 0.01), reason: '$words');
      // On a page that hardly grew, no smaller than three quarters.
      final (whole, more) = await onPage(
        tester,
        words,
        text: 1.01,
        zoom: 1.01,
        room: room,
      );
      expect(more, 2, reason: '$words');
      expect(whole, 1, reason: '$words');
    }
    // Never below six tenths, however much the page grew.
    final (_, lines) = await onPage(
      tester,
      const OneLine(four, style: style),
      text: 1.4,
      zoom: 1.4,
      room: TextSize.body * 2.3,
    );
    expect(lines, 2);
  });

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
      text: 2.3,
    );
    final drawn = paragraph.getTransformTo(null).entry(0, 0);
    final lines = paragraph.size.height / (TextSize.body * 2.3);
    expect(lines, lessThan(1.6), reason: 'one line');
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(drawn, inInclusiveRange(FigureScale.least, FigureScale.beside));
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

  /// How wide the widest run of [words] is drawn at [text] times the
  /// size, unscaled.
  double widestRun(String words, double text) {
    final painter = TextPainter(
      text: TextSpan(text: words, style: style),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.linear(text),
    )..layout();
    var widest = 0.0;
    for (final run in Unbroken.runs(words)) {
      final boxes = painter.getBoxesForSelection(
        TextSelection(baseOffset: run.start, extentOffset: run.end),
      );
      widest = math.max(widest, boxes.last.right - boxes.first.left);
    }
    painter.dispose();
    return widest;
  }

  // Each of these split mid-figure at large text.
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
    // What the line breaker glues to a figure, which
    // the run measured without it, so the digits were broken instead.
    '¥1,250',
    '£1,250,000',
    '(1,250,000)',
    '（−1,250,000）',
    '「1,250,000」',
    'x1,250,000',
    '#1,250,000',
    '2026-10-01',
    // Full width signs and marks people type.
    ..._typed,
  ]) {
    for (final text in [1.5, 2.0]) {
      for (final (what, widget) in [
        ('OneLine', OneLine(words, style: style)),
        ('WholeText', WholeText(words, style: style)),
      ]) {
        testWidgets('$what keeps 「$words」 whole at ${text * 100}%', (
          tester,
        ) async {
          // Narrower than its widest run, which is then shrunk to fit,
          // not below six tenths.
          final room = widestRun(words, text) * 0.7;
          final paragraph = await layIn(
            tester,
            widget,
            text: text,
            width: room,
          );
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
          expect(right.dx - left.dx, lessThanOrEqualTo(room + 0.5));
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

  test('a run takes in what the line breaker glues to its figure', () {
    String found(String words) =>
        Unbroken.runs(words).map((r) => r.textInside(words)).join('|');
    // Before the figure: a bracket, a currency sign, a letter or a mark.
    expect(found('¥1,250'), '¥1,250');
    expect(found('£1,250,000'), '£1,250,000');
    expect(found('#12 與 x3'), '#12|x3');
    // Brackets on both sides, ASCII and full width.
    expect(found('(1,250,000)'), '(1,250,000)');
    expect(found('（−1,250,000）'), '（−1,250,000）');
    expect(found('「1,250,000」'), '「1,250,000」');
    // A date with hyphens is one run, its - no sign.
    expect(found('2026-10-01'), '2026-10-01');
    // Not a Chinese character, Chinese punctuation, a space or a line
    // break: the line breaker may break there.
    expect(found('共691,127,378'), '691,127,378');
    expect(found('繳卡費：355,859,542'), '355,859,542');
    expect(found('−311,985,413（收入的 -53%）'), '−311,985,413|-53%）');
    expect(found('NT\$\n126,000,000'), '126,000,000');
    expect(found('飲食日常 · 10/4'), '10/4');
    // Two figures a letter apart are one run: the line breaker does not
    // break between them.
    expect(Unbroken.runs('1,250x3').length, 1);
  });

  test('a long token of letters and figures is one run, each figure '
      'joined to the run before it, not walked back to the token\'s '
      'start', () {
    final token = 'A1B2' * 5000;
    expect(Unbroken.runs(token), [TextRange(start: 0, end: token.length)]);
    final words = '訂單 $token 已出貨，共 3 件';
    expect(Unbroken.runs(words).map((r) => r.textInside(words)).toList(), [
      token,
      '3',
    ]);
    // Glued to a run before it across a mark the breaker keeps: one run.
    expect(Unbroken.runs('(1,250)x3'), [const TextRange(start: 0, end: 9)]);
  });

  test('a run takes in a full width sign or a mark the line breaker '
      'glues to its figure', () {
    String found(String words) =>
        Unbroken.runs(words).map((r) => r.textInside(words)).join('|');
    expect(found('午餐＄1,250,000'), '＄1,250,000');
    expect(found('NT＄1,250,000'), 'NT＄1,250,000');
    expect(found('約￥1,250,000'), '￥1,250,000');
    expect(found('飲食·1,250,000'), '·1,250,000');
    expect(found('轉帳→1,250,000'), '→1,250,000');
    expect(found('▲2,717,000'), '▲2,717,000');
    expect(found('當日 ▼\u00A01,235,000'), '▼\u00A01,235,000');
    expect(found('№12345678'), '№12345678');
    // Broken after: ＋ and － full width, a dash; a space.
    expect(found('收入＋52,000,000'), '52,000,000');
    expect(found('退款－1,250,000'), '1,250,000');
    expect(found('價差—1,250,000'), '1,250,000');
    expect(found('當日 ▲ 22,500'), '22,500');
  });

  test('a run stops where the line breaker may break: after a / or a - '
      'before a letter', () {
    String found(String words) =>
        Unbroken.runs(words).map((r) => r.textInside(words)).join('|');
    expect(found('訂單 https://shop.example.com/orders/12345'), '12345');
    expect(found('好市多 Costco-Taichung-Store2'), 'Store2');
    expect(found('退款 refund:ORDER-A1B2C3D4E5-99'), 'A1B2C3D4E5-99');
    expect(found('型號 abc-12'), 'abc-12');
    expect(found('見 a/b/3'), '3');
  });

  test('each run is the line breaker\'s own unit: never broken inside, '
      'and broken right before it where it does not fit', () {
    const ten = TextStyle(fontSize: 10);
    TextPainter laid(String words, double width) => TextPainter(
      text: TextSpan(text: words, style: ten),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width);
    double widthOf(String words, TextRange run) {
      final painter = laid(words, double.infinity);
      final boxes = painter.getBoxesForSelection(
        TextSelection(baseOffset: run.start, extentOffset: run.end),
      );
      painter.dispose();
      return boxes.last.right - boxes.first.left;
    }

    for (final words in [
      '訂單 https://shop.example.com/orders/12345',
      '好市多 Costco-Taichung-Store2',
      '退款 refund:ORDER-A1B2C3D4E5-99',
      '共 ¥1,250 與 £1,250,000',
      '共 (1,250,000) 與 （−1,250,000）',
      '共 「1,250,000」 與 x1,250,000 與 #12',
      '匯入 2026-10-01 與 a%3 與 a)3 與 a!3 與 a/3',
      // What people type before a figure, full width
      // or not, and the market's arrow with the space it keeps.
      ..._typed,
    ]) {
      for (final run in Unbroken.runs(words)) {
        final what = '「${run.textInside(words)}」 in 「$words」';
        final room = widthOf(words, run) + 0.5;
        // Never broken inside: laid out as wide as the run, it is on one
        // line.
        final whole = laid(words, room);
        final line = whole.getLineBoundary(TextPosition(offset: run.start));
        whole.dispose();
        expect(line.end, greaterThanOrEqualTo(run.end), reason: what);
        // No wider than the unit: what comes before it may go on the
        // line above.
        final ending = laid(words.substring(0, run.end), room);
        final last = ending.getLineBoundary(TextPosition(offset: run.end - 1));
        ending.dispose();
        expect(last.start, run.start, reason: what);
      }
    }
  });

  // Words with a web address or an order number that
  // has a figure in it, as a record's title or note, at 200 dp and 200%:
  // shrunk to a fifth when the whole token was taken for the figure's run.
  for (final words in [
    '訂單 https://shop.example.com/orders/12345',
    '好市多 Costco-Taichung-Store2',
    '退款 refund:ORDER-A1B2C3D4E5-99',
  ]) {
    for (final (what, widget) in [
      ('OneLine', OneLine(words, style: style)),
      ('WholeText', WholeText(words, style: style)),
    ]) {
      testWidgets('$what keeps 「$words」 readable at 200 dp and 200%', (
        tester,
      ) async {
        final paragraph = await layIn(tester, widget, text: 2, width: 200);
        final drawn = paragraph.getTransformTo(null).entry(0, 0);
        // Shrunk only as far as the line breaker's unit around the
        // figure needs, as 12345 or Store2, never the whole address.
        final widest = widestRun(words, 2);
        expect(
          drawn,
          closeTo(math.max(math.min(1, 200 / widest), FigureScale.least), 1e-3),
        );
        // A unit too wide even at six tenths, as A1B2C3D4E5-99 with the
        // test's square glyphs, is broken as a word that long would be.
        if (widest * FigureScale.least > 200) return;
        for (final run in Unbroken.runs(words)) {
          expect(
            linesOf(paragraph, run),
            1,
            reason: '「${run.textInside(words)}」 broken across lines',
          );
        }
      });
    }
  }

  testWidgets('a figure wider than its room is never shrunk below six '
      'tenths: it is broken instead', (tester) async {
    const words = '1,234,567,890,123,456';
    final paragraph = await layIn(
      tester,
      const WholeText(words, style: style),
      text: 2,
      width: 60,
    );
    final drawn = paragraph.getTransformTo(null).entry(0, 0);
    expect(drawn, closeTo(FigureScale.least, 0.001));
    // Inside its room, through the scale.
    expect(paragraph.size.width * drawn, lessThanOrEqualTo(60.5));
  });

  group('AmountFigure', () {
    Future<(String, double)> amount(
      WidgetTester tester,
      double width,
      double text,
    ) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(text)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: width,
                child: const AmountFigure(unit: 'NT\$', figure: '126,000,000'),
              ),
            ),
          ),
        ),
      );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.byType(RichText),
      );
      return (
        paragraph.text.toPlainText(),
        paragraph.getTransformTo(null).entry(0, 0),
      );
    }

    testWidgets('the unit beside the figure where both fit', (tester) async {
      final (words, drawn) = await amount(tester, 800, 1);
      expect(words, 'NT\$ 126,000,000');
      expect(drawn, 1);
    });

    testWidgets('the unit above the figure, rather than both shrunk '
        'below three quarters', (tester) async {
      // The room is under three quarters of the unit and the figure
      // beside each other, and over it of the figure alone: 11 glyphs.
      final (words, drawn) = await amount(tester, TextSize.hero * 9, 1);
      expect(words, 'NT\$\n126,000,000');
      expect(drawn, greaterThanOrEqualTo(FigureScale.least));
    });

    testWidgets('a size smaller where the figure alone would go below six '
        'tenths', (tester) async {
      final (words, drawn) = await amount(tester, TextSize.hero * 8.2, 1.5);
      expect(words, 'NT\$\n126,000,000');
      expect(drawn, greaterThanOrEqualTo(FigureScale.least));
      final figure = tester
          .renderObject<RenderParagraph>(find.byType(RichText))
          .text
          .getSpanForPosition(const TextPosition(offset: 6));
      expect((figure! as TextSpan).style!.fontSize, TextSize.big);
    });
  });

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
      'above it', (tester) async {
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

  testWidgets('a sentence is in the middle on one line, and from the left '
      'on more', (tester) async {
    Future<(Rect, TextAlign?)> shown(String text) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: SizedBox(width: 300, child: Sentence(text))),
        ),
      );
      return (
        tester.getRect(find.text(text)),
        tester.widget<Text>(find.text(text)).textAlign,
      );
    }

    final (short, _) = await shown('沒有資料');
    expect(short.width, lessThan(100));
    expect(short.center.dx, 400);
    final (long, align) = await shown('這裡還沒有任何資料，' * 6);
    expect(long.height, greaterThan(short.height));
    expect(align, isNull);
    expect(long.left, greaterThanOrEqualTo(250));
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

  testWidgets('a page is crowded with large text, or once it is laid out '
      'narrower than the smallest phone', (tester) async {
    late BuildContext seen;
    Future<(bool, bool)> on(double width, double text) async {
      final scaler = TextScaler.linear(text);
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: Size(width, 800), textScaler: scaler),
          child: PageZoom(
            child: Builder(
              builder: (context) {
                seen = context;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      return (grownText(seen), crowdedPage(seen));
    }

    expect(await on(320, 1), (false, false));
    expect(await on(360, 1), (false, false));
    expect(await on(360, 1.15), (true, true));
    expect(await on(412, 1.15), (true, false));
    expect(await on(360, 1.3), (true, true));
    expect(await on(600, 1.5), (true, true));
    // Words set smaller than usual are not grown.
    expect(await on(360, 0.85), (false, false));
  });

  test('on a page that grew, words are large as the phone asks for them, or '
      'from a tenth more than the page could grow', () {
    ZoomedText on(double width, double text) {
      final scaler = TextScaler.linear(text);
      return ZoomedText(scaler, PageZoom.of(scaler, width));
    }

    expect(asksLarge(on(412, 1.3)), isFalse);
    expect(asksLarge(on(360, 1.3)), isFalse);
    // A page 320 wide grows by a ninth and leaves the rest to its words.
    expect(asksLarge(on(320, 1.3)), isTrue);
    expect(asksLarge(on(412, 1.5)), isTrue);
  });
}

/// Words as people type them, a sign or a mark glued to a figure the
/// line breaker never breaks from it.
const _typed = [
  '午餐＄1,250,000',
  'NT＄1,250,000',
  '約￥1,250,000',
  '飲食·1,250,000',
  '購物•1,250,000',
  '轉帳→1,250,000',
  '▲2,717,000',
  '№12345678',
  '收入＋52,000,000',
  '退款－1,250,000',
  '共￡1,250,000',
  '團購 ¥1,250,000',
  '折扣50％',
  '溫度 36.5℃',
  '當日 ▲\u00A022,500',
  '當日 ▼\u00A01,235,000',
  '價差—1,250,000',
  'café1,250,000',
];
