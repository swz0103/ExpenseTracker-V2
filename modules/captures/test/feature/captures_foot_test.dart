import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/feature/captures_foot.dart';

import '../support/screen.dart';

void main() {
  final pressed = <String>[];
  Widget foot(int count, {bool summed = true}) => CapturesFoot(
    count: count,
    sum: summed ? '343' : null,
    spokenSum: summed ? '343 元' : null,
    onSkip: () => pressed.add('skip'),
    onBook: () => pressed.add('book'),
  );

  testWidgets('books or leaves out what is ticked', (tester) async {
    final handle = tester.ensureSemantics();
    await onScreen(tester, foot(2));
    await tester.tap(find.text('略過'));
    await tester.tap(find.bySemanticsLabel('入帳 2 筆，343 元'));
    expect(pressed, ['skip', 'book']);
    // Booking is what most come for: the wider of the two.
    final [skip, book] = [
      for (final button in tester.widgetList(find.byType(FilledButton)))
        tester.getSize(find.byWidget(button)).width,
    ];
    expect(book, greaterThan(skip * 2));
    handle.dispose();
  });

  testWidgets('does neither while nothing is ticked', (tester) async {
    pressed.clear();
    await onScreen(tester, foot(0));
    await tester.tap(find.text('略過'));
    await tester.tap(find.text('入帳'));
    expect(pressed, isEmpty);
  });

  testWidgets('says only how many where they add up to nothing', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await onScreen(tester, foot(2, summed: false));
    expect(find.text('入帳 2 筆'), findsOneWidget);
    expect(find.bySemanticsLabel('入帳 2 筆'), findsOneWidget);
    handle.dispose();
  });
}
