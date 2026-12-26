import 'package:design/components.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a long line under a panel\'s title goes on below, as large as '
      'a short one', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<double> tall(String detail) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: CenterPanel(
            glyph: Glyph.camera,
            color: AppColors.accent,
            title: '標題',
            detail: detail,
          ),
        ),
      );
      final words = find.text(detail);
      expect(
        find.ancestor(of: words, matching: find.byType(FittedBox)),
        findsNothing,
        reason: 'nothing shrinks it',
      );
      return tester.getSize(words).height;
    }

    final one = await tall('短短一句');
    final long = await tall('這是一句很長很長的說明，手機的寬度放不下，所以要換到下一行繼續寫完它');
    expect(long, greaterThanOrEqualTo(one * 2));
  });
}
