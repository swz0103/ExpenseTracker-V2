import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/feature/reading_sheet.dart';

import '../support/screen.dart';

void main() {
  testWidgets('says its facts, what went wrong, and answers when asked', (
    tester,
  ) async {
    var done = 0;
    await onScreen(
      tester,
      ReadingSheet(
        title: '題目',
        facts: const [(Glyph.card, '讀什麼'), (Glyph.shield, '存哪裡')],
        action: '打開',
        onAction: () => done++,
        note: '沒有連上',
        more: const [Text('另外')],
        question: (ask: '為什麼？', answer: '因為'),
      ),
    );
    for (final text in ['題目', '讀什麼', '存哪裡', '沒有連上', '另外', '為什麼？']) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.text('因為'), findsNothing);
    await tester.tap(find.text('為什麼？'));
    await tester.pumpAndSettle();
    expect(find.text('因為'), findsOneWidget);
    expect(find.text('為什麼？'), findsNothing);
    await tester.tap(find.text('打開'));
    expect(done, 1);
  });

  testWidgets('with nothing wrong and nothing to ask, only its button', (
    tester,
  ) async {
    await onScreen(
      tester,
      const ReadingSheet(title: '題目', facts: [], action: '打開', onAction: null),
    );
    expect(find.byType(Text), findsNWidgets(2));
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });
}
