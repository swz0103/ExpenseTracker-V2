import 'dart:async';

import 'package:design/theme.dart';
import 'package:expense_tracker/src/features/overview/forms/overview_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

/// 調整首頁: hiding a block and showing it again, dragging one to another
/// place, and 恢復預設, each kept in the preferences at once.
void main() {
  setUpAll(loadFonts);

  late OverviewSettings preferences;

  setUp(() => preferences = OverviewSettings());

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: Builder(
            builder: (c) {
              context = c;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    unawaited(editOverview(context, preferences));
    await tester.pumpAndSettle();
  }

  /// The block labels in the order the editor lists them.
  List<String> listed(WidgetTester tester) => [
    for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
      (tile.title! as Text).data!,
  ];

  testWidgets('a block turned off is kept hidden, and on again shown', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('調整首頁'), findsOneWidget);
    expect(listed(tester), ['預算與扣款', '今天的紀錄', '投資行情', '財務分布', '收支對照']);
    await go(tester, ['今天的紀錄']);
    expect(preferences.overview, [
      'plan',
      '!daily',
      '!market',
      '!assets',
      '!flow',
    ]);
    await go(tester, ['今天的紀錄']);
    expect(preferences.overview, contains('daily'));
    expect(preferences.overview, isNot(contains('!daily')));
    // One 首頁 leaves out until asked for is asked for the same way.
    await go(tester, ['投資行情']);
    expect(preferences.overview, contains('market'));
  });

  testWidgets('a block dragged by its handle takes its new place', (
    tester,
  ) async {
    await open(tester);
    final handles = find.byType(ReorderableDragStartListener);
    final rowHeight =
        tester.getCenter(handles.at(1)).dy - tester.getCenter(handles.at(0)).dy;
    final gesture = await tester.startGesture(tester.getCenter(handles.first));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(0, rowHeight * 2.5 / 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    // Moved down past the rows it was dragged over (two and a half, so
    // past three midpoints), the others keeping their order, and kept so.
    expect(listed(tester), ['今天的紀錄', '投資行情', '財務分布', '預算與扣款', '收支對照']);
    expect(preferences.overview, [
      'daily',
      '!market',
      '!assets',
      'plan',
      '!flow',
    ]);
  });

  testWidgets('恢復預設 puts the blocks back as the app has them', (tester) async {
    preferences.overviewSet(['flow', '!plan', 'daily']);
    await open(tester);
    expect(listed(tester).first, '收支對照');
    await go(tester, ['恢復預設']);
    expect(preferences.overview, isNull);
    expect(listed(tester), ['預算與扣款', '今天的紀錄', '投資行情', '財務分布', '收支對照']);

    // 復原 takes its place (D82) and brings back the order kept before.
    await go(tester, ['復原']);
    expect(preferences.overview, ['flow', '!plan', 'daily']);
    expect(listed(tester).first, '收支對照');
  });
}
