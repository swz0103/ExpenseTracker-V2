import 'package:design/theme.dart';
import 'package:expense_tracker/src/features/entries/forms/fields_fold.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fields folded away behind the pill at the form's foot.
void main() {
  Future<void> show(
    WidgetTester tester, {
    required bool open,
    bool viewing = false,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: 300,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  const SizedBox(height: 280),
                  FieldsFold(
                    closed: '手續費 0',
                    open: open,
                    viewing: viewing,
                    onToggle: () {},
                    body: const [SizedBox(height: 120, child: Text('明細'))],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('fields opened under the edge of the form are scrolled into '
      'sight', (tester) async {
    await show(tester, open: false);
    expect(find.text('明細'), findsNothing);
    await show(tester, open: true);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.byType(FieldsFold)).dy,
      lessThanOrEqualTo(301),
    );
    expect(tester.getTopLeft(find.text('明細')).dy, greaterThan(100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('looked at, the fields show with nothing to open', (
    tester,
  ) async {
    await show(tester, open: true, viewing: true);
    expect(find.text('明細'), findsOneWidget);
    expect(find.text('手續費 0'), findsNothing);
  });
}
