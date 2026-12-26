import 'package:design/widget_colors.dart';
import 'package:expense_tracker/src/features/overview/forms/widget_day_face.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

/// 今天還能花, 一鍵記 and 今天和本月 as the app draws them for the preview.
void main() {
  setUpAll(loadFonts);

  Map<String, Object?> item(String entry, String name) => {
    'entry': entry,
    'name': name,
    'amount': '65',
    'say': '記 $name 65',
    'done': '記好了：$name 65',
  };
  final snapshot = <String, Object?>{
    'title': '10 月支出',
    'figure': '12,345',
    'detail': '剩 7,655',
    'progress': 62,
    'pace': 65,
    'dayLabel': '今天還能花',
    'dayFigure': '500',
    'dayDetail': '今天花了 300',
    'dayProgress': 38,
    'dayState': '',
    'usual': {
      'items': [
        item('a', '早餐店'),
        item('b', '捷運'),
        item('c', '咖啡'),
        item('d', '便當'),
      ],
    },
  };

  Future<void> put(WidgetTester tester, Widget face) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: SizedBox(width: 340, child: face)),
        ),
      ),
    );
  }

  testWidgets('今天還能花 shows today alone, and opens', (tester) async {
    var opened = 0;
    await put(tester, TodayFace(snapshot: snapshot, onOpen: () => opened++));
    expect(find.text('今天還能花'), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
    expect(find.text('今天花了 300'), findsOneWidget);
    expect(find.text('12,345'), findsNothing);
    await tester.tap(find.byType(GestureDetector).first);
    expect(opened, 1);
  });

  testWidgets('with no figure chosen it says so', (tester) async {
    await put(tester, const TodayFace(snapshot: null));
    expect(find.text('已隱藏金額'), findsOneWidget);
    expect(find.text('點此打開'), findsOneWidget);
  });

  testWidgets('over today\'s share its words are gold, over the month red', (
    tester,
  ) async {
    Color? color(String text) =>
        tester.widget<Text>(find.text(text)).style?.color;
    await put(tester, TodayFace(snapshot: {...snapshot, 'dayState': 'near'}));
    expect(color('今天還能花'), WidgetColors.near);
    await put(tester, TodayFace(snapshot: {...snapshot, 'dayState': 'over'}));
    expect(color('今天還能花'), WidgetColors.expense);
  });

  testWidgets('一鍵記 lists four and records the one tapped', (tester) async {
    final recorded = <String>[];
    await put(tester, UsualFace(snapshot: snapshot, onRecord: recorded.add));
    expect(find.text('一鍵記'), findsOneWidget);
    for (final name in ['早餐店', '捷運', '咖啡', '便當']) {
      await tester.tap(find.bySemanticsLabel('記 $name 65'));
    }
    expect(recorded, ['a', 'b', 'c', 'd']);
    expect(find.text('復原'), findsNothing);
  });

  testWidgets('what was recorded is said, and 復原 takes it back', (
    tester,
  ) async {
    var undone = 0;
    await put(
      tester,
      UsualFace(
        snapshot: snapshot,
        tapped: (line: '記好了：早餐店 65', undo: () => undone++),
      ),
    );
    expect(find.text('記好了：早餐店 65'), findsOneWidget);
    expect(find.text('一鍵記'), findsNothing);
    await tester.tap(find.bySemanticsLabel('復原'));
    expect(undone, 1);
  });

  testWidgets('with nothing usual it says when there will be', (tester) async {
    await put(
      tester,
      const UsualFace(
        snapshot: {
          'usual': {'items': <Object?>[]},
        },
      ),
    );
    expect(find.text('同一筆記過 3 次，就會列在這裡'), findsOneWidget);
  });

  testWidgets('一鍵記 has its four side by side', (tester) async {
    await put(tester, UsualFace(snapshot: snapshot));
    final tops = {
      for (final name in ['早餐店', '捷運', '咖啡', '便當'])
        tester.getTopLeft(find.text(name)).dy,
    };
    expect(tops, hasLength(1));
  });

  testWidgets('今天和本月 has today, the month in one line, three to record '
      'and the two buttons', (tester) async {
    final asked = <String>[];
    await put(
      tester,
      CombinedFace(
        snapshot: snapshot,
        onOpen: () => asked.add('open'),
        onExpense: () => asked.add('expense'),
        onIncome: () => asked.add('income'),
        onRecord: asked.add,
      ),
    );
    expect(find.text('500'), findsOneWidget);
    expect(find.text('便當'), findsNothing);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    for (final part in ['12,345', '剩 7,655']) {
      expect(top(part), moreOrLessEquals(top('10 月支出'), epsilon: 1));
    }
    expect(find.text('今天花了 300'), findsNothing);
    await tester.tap(find.text('10 月支出'));
    for (final label in ['記 捷運 65', '記支出', '記收入']) {
      await tester.tap(find.bySemanticsLabel(label));
    }
    expect(asked, ['open', 'b', 'expense', 'income']);
  });

  testWidgets('今天和本月 says what was just recorded, and that the figure does '
      'not count it yet', (tester) async {
    var undone = 0;
    await put(tester, CombinedFace(snapshot: snapshot));
    expect(find.text('一鍵記'), findsNothing);
    await put(
      tester,
      CombinedFace(
        snapshot: snapshot,
        tapped: (line: '記好了：早餐店 65', undo: () => undone++),
      ),
    );
    expect(find.text('記好了：早餐店 65'), findsOneWidget);
    expect(find.text('打開 App 才會算進去'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('復原'));
    expect(undone, 1);
  });

  testWidgets('without figures it keeps the entries and the buttons', (
    tester,
  ) async {
    await put(tester, CombinedFace(snapshot: {'usual': snapshot['usual']}));
    expect(find.text('已隱藏金額'), findsOneWidget);
    expect(find.text('10 月支出'), findsNothing);
    expect(find.text('早餐店'), findsOneWidget);
    expect(find.bySemanticsLabel('記支出'), findsOneWidget);
  });
}
