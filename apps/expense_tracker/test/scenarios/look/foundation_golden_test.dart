import 'package:design/charts/trend_line.dart';
import 'package:design/components.dart';
import 'package:design/dialogs.dart';
import 'package:design/display/amount_text.dart';
import 'package:design/feedback.dart';
import 'package:design/glyphs.dart';
import 'package:design/period_switch.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/places.dart' show loadFonts;

/// The shared pieces of the redesign (stage 0, 2026-12-20) as pictures,
/// in each look: 淺色, 深色 and 高對比, light and dark. A change to how
/// they are drawn shows up here first; when it is meant, run
/// `flutter test --update-goldens test/scenarios/look` and look at the
/// pictures before keeping them.
void main() {
  setUpAll(loadFonts);

  for (final (name, dark, contrast) in const [
    ('light', false, false),
    ('dark', true, false),
    ('contrast', false, true),
    ('dark_contrast', true, true),
  ]) {
    testWidgets('the shared pieces, $name', (tester) async {
      Shade.dark = dark;
      Shade.contrast = contrast;
      addTearDown(() => Shade.dark = Shade.contrast = false);
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(),
          home: const Scaffold(body: _Sheet()),
        ),
      );
      await expectLater(
        find.byType(_Sheet),
        matchesGoldenFile('goldens/foundation_$name.png'),
      );
    });
  }
}

/// One of each: the month switch, a day of records, a trend line with
/// its grid and next milestone, the undo note and a choice pair.
class _Sheet extends StatelessWidget {
  const _Sheet();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.paper,
    child: Padding(
      padding: const EdgeInsets.all(Space.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MonthSwitch(month: (2026, 9), now: (2026, 10), onChanged: (_) {}),
          const SizedBox(height: Space.s2),
          TimelineRecord(
            glyph: Glyph.food,
            color: Palette.orange,
            title: '早餐',
            detail: '現金',
            amount: AmountText.of(
              180,
              sense: AmountSense.spending,
              style: TextStyle(
                color: AppColors.negative,
                fontWeight: FontWeight.w700,
              ),
            ),
            below: true,
          ),
          TimelineRecord(
            glyph: Glyph.salary,
            color: Palette.green,
            title: '薪水',
            detail: '銀行',
            amount: AmountText.of(
              52000,
              sense: AmountSense.income,
              style: TextStyle(
                color: AppColors.positive,
                fontWeight: FontWeight.w700,
              ),
            ),
            above: true,
          ),
          const SizedBox(height: Space.s3),
          TrendLine(
            height: 150,
            points: [
              for (var i = 0; i < 7; i++)
                (
                  day: DateTime.utc(2026, 4 + i),
                  value: 1180000 + i * 42000 - (i.isOdd ? 30000 : 0),
                ),
            ],
            color: AppColors.accent,
            step: 50000,
            goal: 1500000,
            marks: const {2},
            spoken: '',
          ),
          const SizedBox(height: Space.s3),
          Material(
            color: const Color(0xFF323232),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.s3),
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Colors.white),
                child: UndoNote(
                  done: '已刪除 早餐',
                  undo: () {},
                  again: '再記一筆',
                  onAgain: () {},
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.s3),
          Row(
            children: [
              Expanded(child: DialogChoice('取消', onTap: () {})),
              const SizedBox(width: Space.s3),
              const Expanded(
                child: DialogChoice('清空', onTap: null, tone: ChoiceTone.danger),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
