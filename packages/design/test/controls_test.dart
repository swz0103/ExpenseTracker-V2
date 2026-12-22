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
        AnimatedContainer box(String label) => tester.widget(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(AnimatedContainer),
          ),
        );
        final words = tester.widget<Text>(find.text('年')).style!.color!;
        final rest = box('月');
        expect((rest.decoration! as BoxDecoration).color, isNull);
        final fill = (box('年').decoration! as BoxDecoration).color!;
        expect(contrastOf(fill, AppColors.tile), greaterThan(1.2));
        expect(contrastOf(words, fill), greaterThanOrEqualTo(4.5));
      }
    });
  }
}
