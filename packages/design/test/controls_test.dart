import 'package:design/controls.dart';
import 'package:design/design_system.dart' show contrastOf;
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => Shade.show(dark: false));

  for (final dark in [false, true]) {
    testWidgets('the chosen segment stands out from its track and its words '
        'read on it, ${dark ? 'dark' : 'light'}', (tester) async {
      Shade.show(dark: dark);
      for (final color in [AppColors.accent, AppColors.negative]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Segments(
                labels: const ['月', '年'],
                selected: 1,
                selectedColor: color,
                onChanged: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        Color? fillUnder(String label) =>
            (tester
                        .widget<AnimatedContainer>(
                          find.ancestor(
                            of: find.text(label),
                            matching: find.byType(AnimatedContainer),
                          ),
                        )
                        .decoration!
                    as BoxDecoration)
                .color;
        final fill = fillUnder('年')!;
        expect(fillUnder('月'), isNull);
        expect(contrastOf(fill, AppColors.tile), greaterThan(1.2));
        final words = tester.widget<Text>(find.text('年')).style!.color!;
        expect(contrastOf(words, fill), greaterThanOrEqualTo(4.5));
      }
    });
  }
}
