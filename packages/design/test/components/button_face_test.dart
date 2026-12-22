import 'package:design/components/action_button.dart';
import 'package:design/components/button_face.dart';
import 'package:design/controls.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(WidgetTester tester, Widget child, {double text = 1}) =>
      tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(text)),
            child: Scaffold(
              body: Column(
                children: [SizedBox(width: 160, child: child)],
              ),
            ),
          ),
        ),
      );

  /// The coloured part of the button on screen.
  Size face(WidgetTester tester) => tester.getSize(find.byType(Ink));

  testWidgets('a button looks lower than it is pressed: its edges above and '
      'under the face press it too', (tester) async {
    var pressed = 0;
    await show(
      tester,
      ButtonFace(
        color: Colors.white,
        onTap: () => pressed++,
        child: const Text('入帳'),
      ),
    );
    final whole = tester.getRect(find.byType(ButtonFace));
    expect(whole.height, Space.target);
    expect(face(tester).height, Controls.button);

    await tester.tapAt(whole.topCenter + const Offset(0, 2));
    await tester.tapAt(whole.bottomCenter - const Offset(0, 2));
    expect(pressed, 2);
  });

  testWidgets('larger words make the button taller, and are not cut', (
    tester,
  ) async {
    await show(
      tester,
      ActionButton(icon: Glyph.add, label: '記一筆', onTap: () {}),
      text: 2,
    );
    expect(tester.getSize(find.byType(ButtonFace)).height, greaterThan(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a choice of a switch is pressed anywhere in 48 dp', (
    tester,
  ) async {
    var chosen = 0;
    await show(
      tester,
      Segments(
        labels: const ['本月', '全部'],
        selected: 0,
        onChanged: (i) => chosen = i,
      ),
    );
    final whole = tester.getRect(find.byType(Segments));
    expect(whole.height, Space.target);
    await tester.tapAt(whole.topRight + const Offset(-20, 2));
    expect(chosen, 1);
  });
}
