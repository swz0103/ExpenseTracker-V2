import 'package:design/app_mark.dart';
import 'package:design/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recap/src/feature/story_card.dart';

import '../support/screen.dart';

void main() {
  testWidgets('what it comes down to stands on the tint, under the month, '
      'what is told and whose app it is from; the rest under it', (
    tester,
  ) async {
    await onScreen(
      tester,
      StoryCard(
        month: month,
        title: '存下多少',
        color: Colors.teal,
        head: const [Text('數字')],
        children: const [Text('內容')],
      ),
    );
    double top(String words) => tester.getTopLeft(find.text(words)).dy;
    final down = [
      for (final words in ['2026 年 9 月', '存下多少', '數字', '內容']) top(words),
    ];
    expect(down, [...down]..sort());
    Finder tinted(Finder what) =>
        find.descendant(of: find.byType(ColorCard), matching: what);
    expect(tinted(find.text('記帳本')), findsOneWidget);
    expect(tinted(find.byType(AppMark)), findsOneWidget);
    expect(tinted(find.text('數字')), findsOneWidget);
    expect(tinted(find.text('內容')), findsNothing);
  });

  testWidgets('small cards stand side by side, and under one another with '
      'large text', (tester) async {
    Future<(Offset, Offset)> at(double text) async {
      await onScreen(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(text)),
            child: const SmallCards([
              SmallCard(color: Colors.teal, title: '甲', detail: '1'),
              SmallCard(color: Colors.teal, title: '乙', detail: '2'),
            ]),
          ),
        ),
      );
      return (
        tester.getTopLeft(find.text('甲')),
        tester.getTopLeft(find.text('乙')),
      );
    }

    final (one, two) = await at(1);
    expect((one.dy, one.dx < two.dx), (two.dy, true));
    final (first, second) = await at(2);
    expect((first.dx, first.dy < second.dy), (second.dx, true));
  });

  testWidgets('a figure is said as it is spoken', (tester) async {
    final semantics = tester.ensureSemantics();
    await onScreen(tester, const StoryFigure('••••', spoken: '金額已隱藏'));
    expect(find.bySemanticsLabel('金額已隱藏'), findsOneWidget);
    semantics.dispose();
  });
}
