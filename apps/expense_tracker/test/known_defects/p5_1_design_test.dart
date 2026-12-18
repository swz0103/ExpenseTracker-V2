// Work package 5.1: words that can be pressed read clearly.
import 'package:design/components.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/features/entries/forms/compose_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => Shade.dark = false);

  for (final dark in [false, true]) {
    testWidgets('DSN-01: the 收入 and 轉帳 tabs of 記一筆 read at 4.5:1 on '
        'the sheet and the paper, ${dark ? 'dark' : 'light'}', (tester) async {
      Shade.dark = dark;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryTypeTabs(
              labels: const ['支出', '收入', '轉帳'],
              selected: 0,
              color: Colors.red,
              onChanged: (_) {},
            ),
          ),
        ),
      );
      // The sheet 記一筆 opens on, and the paper under it.
      const under = {'panel': AppColors.panel, 'paper': AppColors.paper};
      for (final label in ['收入', '轉帳']) {
        final colour = tester.widget<Text>(find.text(label)).style!.color!;
        for (final MapEntry(key: name, value: background) in under.entries) {
          expect(
            contrastOf(colour, background),
            greaterThanOrEqualTo(4.5),
            reason: '$label tab on $name',
          );
        }
      }
      if (!dark) {
        expect(AppColors.panel, isSameColorAs(const Color(0xFFFFFFFF)));
      }
    });
  }
}
