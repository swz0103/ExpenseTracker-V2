import 'package:design/components/tool_button.dart';
import 'package:design/glyphs.dart';
import 'package:design/keys.dart';
import 'package:design/status_look.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a status that asks for attention: its words on its colour, '
      'read as it says', (tester) async {
    const look = StatusLook(
      id: 'over',
      words: '超支',
      color: AppColors.negative,
      glyph: Glyph.check,
      alerts: true,
      spoken: '超支 300 元',
    );
    expect(
      const StatusLook(
        id: 'a',
        words: 'w',
        color: AppColors.ink,
        glyph: Glyph.check,
      ).spoken,
      'w',
    );
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: StatusBadge(look))),
    );
    expect(find.text('超支'), findsOneWidget);
    expect(find.bySemanticsLabel('超支 300 元'), findsOneWidget);
  });

  testWidgets('a tool on 更多: its name and line, pressed by its key', (
    tester,
  ) async {
    var pressed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ToolButton(
            glyph: Glyph.check,
            color: Palette.violet,
            label: '代墊與借貸',
            detail: '沒有欠款',
            onTap: () => pressed++,
          ),
        ),
      ),
    );
    expect(find.text('沒有欠款'), findsOneWidget);
    await tester.tap(find.byKey(Keys.tool('代墊與借貸')));
    expect(pressed, 1);
  });
}
