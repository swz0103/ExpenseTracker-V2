import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_goals/src/feature/goal_icon_choice.dart';
import 'package:ledger_goals/src/model/words.dart';

import '../support/fake_goals.dart';

void main() {
  testWidgets('every icon has a glyph and a name, 48 dp to tap, and rows '
      'as wide as the page', (tester) async {
    final semantics = tester.ensureSemantics();
    final picked = <String>[];
    await onScreen(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: 320,
          child: GoalIconChoice(
            glyphOf: Glyph.values.byName,
            color: AppColors.accent,
            chosen: 'plane',
            onChosen: picked.add,
          ),
        ),
      ),
    );
    final buttons = find.byType(IconChoiceButton);
    expect(buttons, findsNWidgets(GoalWords.icons.length));
    expect(tester.getSize(buttons.first).shortestSide, 48);
    final right = [
      for (final button in buttons.evaluate())
        tester.getTopRight(find.byWidget(button.widget)).dx,
    ].reduce((a, b) => a > b ? a : b);
    expect(right, closeTo(340, 0.5));
    await tester.tap(find.bySemanticsLabel('圖示：手機'));
    expect(picked, ['phone']);
    semantics.dispose();
  });

  testWidgets('narrower than two icons, one to a row', (tester) async {
    await onScreen(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: 60,
          child: GoalIconChoice(
            glyphOf: Glyph.values.byName,
            color: AppColors.accent,
            chosen: 'plane',
            onChosen: (_) {},
          ),
        ),
      ),
    );
    final lefts = {
      for (final button in find.byType(IconChoiceButton).evaluate())
        tester.getTopLeft(find.byWidget(button.widget)).dx,
    };
    expect(lefts, hasLength(1));
  });

  testWidgets('the name is typed under its label', (tester) async {
    final name = TextEditingController();
    addTearDown(name.dispose);
    await onScreen(
      tester,
      GoalNameField(
        controller: name,
        color: AppColors.accent,
        autofocus: false,
      ),
    );
    expect(find.text('點這裡取個名字'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '換手機');
    expect(name.text, '換手機');
    expect(find.text('名稱'), findsOneWidget);
  });
}
