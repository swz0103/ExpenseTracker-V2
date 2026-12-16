import 'package:design/components.dart';
import 'package:design/type.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// [wordsWidth] lays each figure out once and keeps its width, so a row
/// of figure cards built again with the same figures measures nothing,
/// at 100% as at any text size (review 140, R140-7).
void main() {
  Widget cards(List<String> figures, {double text = 1}) => MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(text)),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(
          width: 320,
          child: CardRow([
            for (final figure in figures) Text(figure),
          ], fit: FigureCard.fitOf(figures)),
        ),
      ),
    ),
  );

  testWidgets('a row built again with the same figures measures nothing', (
    tester,
  ) async {
    await tester.pumpWidget(cards(['12,345', '678']));
    final first = wordsLaidOut;
    await tester.pumpWidget(cards(['12,345', '678']));
    await tester.pumpWidget(cards(['12,345', '678']));
    expect(wordsLaidOut, first);
    // A new figure is measured, once.
    await tester.pumpWidget(cards(['12,346', '678']));
    expect(wordsLaidOut, first + 1);
    await tester.pumpWidget(cards(['12,346', '678']));
    expect(wordsLaidOut, first + 1);
    // And at another text size, which draws it at another width.
    await tester.pumpWidget(cards(['12,346', '678'], text: 1.3));
    final larger = wordsLaidOut;
    expect(larger, greaterThan(first + 1));
    await tester.pumpWidget(cards(['12,346', '678'], text: 1.3));
    expect(wordsLaidOut, larger);
    // Fonts loaded, as the app's own: the same words take another width,
    // so they are measured again.
    await PaintingBinding.instance.handleSystemMessage({'type': 'fontsChange'});
    await tester.pumpWidget(cards(['12,346', '678'], text: 1.3));
    expect(wordsLaidOut, greaterThan(larger));
  });

  testWidgets('a width measured is the width laid out', (tester) async {
    late double kept;
    late double again;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(
          builder: (context) {
            const style = TextStyle(fontSize: 20);
            kept = wordsWidth(context, '1,234,567', style);
            again = wordsWidth(context, '1,234,567', style);
            return const SizedBox();
          },
        ),
      ),
    );
    final painter = TextPainter(
      text: const TextSpan(text: '1,234,567', style: TextStyle(fontSize: 20)),
      textDirection: TextDirection.ltr,
    )..layout();
    expect(kept, painter.width);
    expect(again, kept);
    painter.dispose();
  });

  testWidgets('review 155 R155-9: unscaled where asked, as words drawn '
      'at their own size are, and kept apart from the scaled', (tester) async {
    late double unscaled;
    late double scaled;
    late double plain;
    const style = TextStyle(fontSize: 12);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) {
              unscaled = wordsWidth(
                context,
                '▲ 12%',
                style,
                scaler: TextScaler.noScaling,
              );
              scaled = wordsWidth(context, '▲ 12%', style);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(
          builder: (context) {
            plain = wordsWidth(context, '▲ 12%', style);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(unscaled, plain);
    expect(scaled, greaterThan(unscaled * 1.5));
  });

  testWidgets('review 146 LOW-2: measured in bold where the phone draws '
      'text bold, as Text is; kept apart from its colour', (tester) async {
    final widths = <double>[];
    Widget measure(TextStyle style, {bool bold = false}) => MediaQuery(
      data: MediaQueryData(boldText: bold),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(
          builder: (context) {
            widths.add(wordsWidth(context, '漲 1,234.5', style));
            return const SizedBox();
          },
        ),
      ),
    );
    const plain = TextStyle(fontSize: 21, fontWeight: FontWeight.w400);
    await tester.pumpWidget(measure(plain));
    final start = wordsLaidOut;
    // 粗體文字 on: the bold words, another width than the plain ones.
    await tester.pumpWidget(measure(plain, bold: true));
    expect(wordsLaidOut, start + 1);
    // The same as words asked for in bold, which Text draws alike.
    await tester.pumpWidget(
      measure(plain.copyWith(fontWeight: FontWeight.bold)),
    );
    expect(wordsLaidOut, start + 1);
    final painter = TextPainter(
      text: const TextSpan(
        text: '漲 1,234.5',
        style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    expect(widths[1], painter.width);
    painter.dispose();
    // Red, green and underlined: one width, measured once.
    for (final color in [const Color(0xFFD0342C), const Color(0xFF1E8E3E)]) {
      await tester.pumpWidget(
        measure(
          plain.copyWith(color: color, decoration: TextDecoration.underline),
        ),
      );
    }
    expect(wordsLaidOut, start + 1);
    expect(widths.last, widths.first);
  });
}
