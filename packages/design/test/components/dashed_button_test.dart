import 'package:design/components.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _show(
  WidgetTester tester, {
  double width = 300,
  double text = 1,
  VoidCallback? onTap,
}) => tester.pumpWidget(
  MaterialApp(
    theme: appTheme(),
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(text)),
      child: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: DashedButton(label: '幫某人付錢', onTap: onTap ?? () {}),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('pressed anywhere on its row, 48 dp or higher, and read as '
      'one button', (tester) async {
    final semantics = tester.ensureSemantics();
    var pressed = 0;
    await _show(tester, onTap: () => pressed++);
    final box = tester.getRect(find.byType(DashedButton));
    expect(box.height, greaterThanOrEqualTo(48));
    expect(box.width, 300);
    // At its far end, away from the words.
    await tester.tapAt(box.centerRight - const Offset(12, 0));
    expect(pressed, 1);
    expect(
      tester.getSemantics(find.bySemanticsLabel('幫某人付錢')),
      matchesSemantics(
        label: '幫某人付錢',
        isButton: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('the outline is dashed: strokes with gaps, all round', (
    tester,
  ) async {
    await _show(tester);
    // Many short strokes, not one line round it.
    final longest = <double>[];
    expect(
      find.byType(DashedButton),
      paints..everything((method, arguments) {
        if (method == #drawPath) {
          final box = (arguments.first as Path).getBounds();
          longest.add(box.longestSide);
        }
        return true;
      }),
    );
    expect(longest.length, greaterThan(20));
    expect(longest.every((side) => side < 24), isTrue);
  });

  testWidgets('on a narrow phone at 200% its words are whole', (tester) async {
    await _show(tester, width: 120, text: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('幫某人付錢'), findsOneWidget);
  });
}
