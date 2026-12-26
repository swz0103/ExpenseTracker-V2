import 'package:design/glyphs.dart';
import 'package:design/keys.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/features/entries/forms/fields_fold.dart';
import 'package:expense_tracker/src/features/entries/forms/form_foot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

/// The foot of an entry being written: one row, the fold's pill, 暫存 and
/// 取消 as marks (2026-12-25).
void main() {
  setUpAll(loadFonts);

  Future<List<String>> show(
    WidgetTester tester, {
    double width = 320,
    double text = 1,
    bool folds = true,
    String closed = '商家、標籤、備註',
    bool danger = false,
  }) async {
    final done = <String>[];
    tester.view.physicalSize = Size(width, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: MediaQuery.withClampedTextScaling(
            minScaleFactor: text,
            maxScaleFactor: text,
            child: Column(
              children: [
                FormFoot(
                  fold: folds
                      ? FieldsFold(
                          headingKey: Keys.extras,
                          closed: closed,
                          open: false,
                          viewing: false,
                          onToggle: () => done.add('fold'),
                          body: const [],
                        )
                      : null,
                  discard: danger ? '刪除' : '暫存',
                  glyph: danger ? Glyph.trash : Glyph.archive,
                  danger: danger,
                  onDiscard: () => done.add('discard'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return done;
  }

  testWidgets('the fold, 暫存 and 取消 stand in one row, each 48 dp to tap '
      'and named', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final text in [1.0, 1.6]) {
      final done = await show(tester, text: text);
      final all = [
        for (final key in [Keys.extras, Keys.discard, Keys.cancelEdit])
          tester.getRect(find.byKey(key)),
      ];
      expect({for (final rect in all) rect.center.dy.round()}, hasLength(1));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      expect(find.byTooltip('暫存'), findsOneWidget);
      expect(find.byTooltip('取消'), findsOneWidget);
      await tester.tap(find.byKey(Keys.extras));
      await tester.tap(find.byKey(Keys.discard));
      expect(done, ['fold', 'discard']);
    }
    semantics.dispose();
  });

  testWidgets('a long note is cut on the pill, and moves nothing', (
    tester,
  ) async {
    await show(tester);
    final before = tester.getRect(find.byKey(Keys.discard));
    await show(tester, closed: '全聯福利中心 · #家用 · 週末要煮的菜和下週的早餐');
    expect(tester.getRect(find.byKey(Keys.discard)), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('刪除 is in the danger colour; without a fold the marks stay '
      'at the right', (tester) async {
    await show(tester, folds: false, danger: true);
    final mark = tester.widget<GlyphIcon>(
      find.descendant(
        of: find.byKey(Keys.discard),
        matching: find.byType(GlyphIcon),
      ),
    );
    expect(mark.color, AppColors.danger);
    expect(tester.getRect(find.byKey(Keys.cancelEdit)).right, greaterThan(290));
  });
}
