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
