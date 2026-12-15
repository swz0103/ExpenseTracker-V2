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
}
