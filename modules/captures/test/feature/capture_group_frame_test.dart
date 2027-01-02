import 'package:design/theme.dart';
import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/feature/capture_group_frame.dart';

import '../support/screen.dart';

void main() {
  final done = <String>[];

  Future<void> show(
    WidgetTester tester,
    int count, {
    bool whole = true,
    String? spoken,
  }) async {
    done.clear();
    await onScreen(
      tester,
      SingleChildScrollView(
        child: CaptureGroupFrame(
          look: (Glyph.receipt, AppColors.accent),
          name: '示範',
          button: CaptureGroupButton(
            '選卡片',
            () => done.add('button'),
            spoken: spoken,
          ),
          count: count,
          row: (_, i) => Semantics(container: true, child: Text('第 $i 列')),
          onAll: whole ? null : () => done.add('all'),
        ),
      ),
    );
  }

  int rows(WidgetTester tester) =>
      tester.widgetList(find.textContaining(RegExp(r'^第 \d+ 列$'))).length;

  testWidgets('a long group begins with a few, the rest one tap away', (
    tester,
  ) async {
    await show(tester, 9, whole: false);
    expect(rows(tester), 5);
    await tester.tap(find.text('看全部 9 筆'));
    expect(done, ['all']);
    await show(tester, 9);
    expect(rows(tester), 9);
    await show(tester, 8, whole: false);
    expect(rows(tester), 8);
    expect(find.textContaining('看全部'), findsNothing);
  });

  testWidgets('its name is a heading, and its button says what it is', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(tester, 1, spoken: '選卡片，日常卡');
    expect(
      tester.getSemantics(find.text('示範')),
      isSemantics(isHeader: true, label: '示範'),
    );
    await tester.tap(find.bySemanticsLabel('選卡片，日常卡'));
    expect(done, ['button']);
    handle.dispose();
  });
}
