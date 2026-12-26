import 'package:design/components/marks.dart' show TickSwitch;
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_import_export/src/feature/import_days.dart';

void main() {
  Future<void> show(WidgetTester tester, Widget child, {double scale = 1}) =>
      tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 780),
              textScaler: TextScaler.linear(scale),
            ),
            child: Scaffold(
              body: Center(child: SizedBox(width: 320, child: child)),
            ),
          ),
        ),
      );

  testWidgets('the head of a day says the day, its lines and whether they '
      'show', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await show(
      tester,
      DayHead(
        day: DateTime(2026, 10, 1),
        count: 3,
        open: false,
        onTap: () => taps++,
      ),
    );
    expect(find.text('10/1 週四'), findsOneWidget);
    expect(find.text('3 筆'), findsOneWidget);
    expect(find.bySemanticsLabel('10/1 週四，3 筆'), findsOneWidget);
    await tester.tap(find.byType(DayHead));
    expect(taps, 1);
    semantics.dispose();
  });

  ImportRow row({
    bool ticked = true,
    VoidCallback? onTap,
    (String, VoidCallback)? change,
    List<String> notes = const [],
  }) => ImportRow(
    mark: (Glyph.tag, Colors.orange),
    title: '早餐店',
    detail: '飲食',
    amount: '−120',
    spoken: '支出 120 元',
    tone: AppColors.negative,
    ticked: ticked,
    onTap: onTap ?? () {},
    notes: notes,
    change: change,
  );

  testWidgets('a line is ticked by its row or by its mark; its amount fades '
      'when it is left out', (tester) async {
    var taps = 0;
    await show(tester, row(onTap: () => taps++));
    Color colour() => tester.widget<Text>(find.text('−120')).style!.color!;
    expect(colour(), AppColors.negative);
    await tester.tap(find.text('早餐店'));
    await tester.tap(find.byType(TickSwitch));
    expect(taps, 2);
    await show(tester, row(ticked: false));
    expect(colour(), AppColors.hint);
  });

  testWidgets('what is said of a line is under it, and so is its other way', (
    tester,
  ) async {
    var changed = 0;
    await show(
      tester,
      row(notes: ['帳本裡可能已經有'], change: ('當成退款', () => changed++)),
    );
    expect(
      tester.getTopLeft(find.text('帳本裡可能已經有')).dy,
      greaterThan(tester.getBottomLeft(find.text('飲食')).dy - 1),
    );
    await tester.tap(find.text('當成退款'));
    expect(changed, 1);
  });

  testWidgets('at a large text size the amount is under the shop, not '
      'beside it', (tester) async {
    await show(tester, row());
    double top(String words) => tester.getTopLeft(find.text(words)).dy;
    expect(top('−120'), lessThan(tester.getBottomLeft(find.text('早餐店')).dy));
    await show(tester, row(), scale: 2);
    expect(top('−120'), greaterThan(top('飲食')));
    expect(tester.takeException(), isNull);
  });
}
