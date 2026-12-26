import 'package:design/search_box.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<InputDecoration> show(
    WidgetTester tester, {
    VoidCallback? onClear,
    bool onSheet = false,
  }) async {
    late InputDecoration look;
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextField(
              decoration: look = searchBoxLook(
                context,
                hint: '找店家',
                onClear: onClear,
                onSheet: onSheet,
              ),
            ),
          ),
        ),
      ),
    );
    return look;
  }

  testWidgets('it says what may be typed, and has a clear button once '
      'something is', (tester) async {
    await show(tester);
    expect(find.text('找店家'), findsOneWidget);
    expect(find.byTooltip('清除搜尋'), findsNothing);
    var cleared = 0;
    await show(tester, onClear: () => cleared++);
    await tester.tap(find.byTooltip('清除搜尋'));
    expect(cleared, 1);
  });

  testWidgets('it is pressed in 48 dp, its pill a little less high', (
    tester,
  ) async {
    final look = await show(tester);
    final field = tester.getRect(find.byType(TextField));
    expect(field.height, greaterThanOrEqualTo(48));
    final pill = look.border!.getOuterPath(field).getBounds();
    expect(pill.height, lessThan(field.height));
    expect(pill.width, field.width);
    expect(look.border!.getInnerPath(field).getBounds().height, pill.height);
  });

  testWidgets('with large text its hint may take two lines, but not once '
      'something is typed', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              child: Builder(
                builder: (context) => TextField(
                  decoration: searchBoxLook(
                    context,
                    hint: '國家或幣別，例如日本',
                    onClear: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final empty = tester.getSize(find.byType(TextField)).height;
    await tester.enterText(find.byType(TextField), '克朗');
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(TextField)).height,
      lessThan(empty * 0.75),
    );
  });

  testWidgets('on a sheet, white itself, the pill is a sheet\'s grey', (
    tester,
  ) async {
    expect((await show(tester)).fillColor, AppColors.field);
    expect((await show(tester, onSheet: true)).fillColor, AppColors.surface);
  });
}
