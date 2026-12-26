import 'package:design/design_system.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/messages/icon_messages.dart';
import 'package:expense_tracker/src/core/widgets/category_icons.dart';
import 'package:expense_tracker/src/core/widgets/icon_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 選圖示: the groups as pills, the search over all of them, and what a tap
/// gives back.
void main() {
  /// Opens the picker over the category marks; what it closes with is
  /// put in the list given back.
  Future<List<String?>> open(WidgetTester tester, {double scale = 1}) async {
    tester.view
      ..physicalSize = const Size(360, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final closed = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () async => closed.add(
                await pickIcon(
                  context,
                  groups: categoryIconGroups,
                  selected: 'cup',
                  color: AppColors.accent,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return closed;
  }

  int shown() => find.byType(IconChoiceSquare).evaluate().length;

  testWidgets('every group is there, and only what is in sight is built', (
    tester,
  ) async {
    final closed = await open(tester);
    expect(find.text(IconWords.title), findsOneWidget);
    expect(find.text(categoryIconGroups.first.$1), findsNWidgets(2));
    expect(shown(), lessThan(80));
    final chosen = tester.widget<IconChoiceSquare>(
      find.descendant(
        of: find.bySemanticsLabel(IconWords.mark('咖啡')),
        matching: find.byType(IconChoiceSquare),
      ),
    );
    expect(chosen.selected, isTrue);
    await tester.tap(find.bySemanticsLabel(IconWords.mark('漢堡')));
    await tester.pumpAndSettle();
    expect(closed, ['burger']);
  });

  testWidgets('a pill shows its group alone, from its top', (tester) async {
    await open(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    final (second, marks) = categoryIconGroups[1];
    await tester.tap(find.bySemanticsLabel(second).first);
    await tester.pumpAndSettle();
    // Its name is on the pill only: nothing else to tell it from.
    expect(find.text(second), findsOneWidget);
    expect(find.text(marks.first.$2), findsOneWidget);
    expect(find.text('漢堡'), findsNothing);
  });

  testWidgets('the search looks through every group by name', (tester) async {
    final closed = await open(tester);
    await tester.tap(find.byTooltip(IconWords.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '披薩');
    await tester.pumpAndSettle();
    expect(shown(), 1);
    await tester.enterText(find.byType(TextField), '沒有這個');
    await tester.pumpAndSettle();
    expect(find.text(IconWords.notFound('沒有這個')), findsOneWidget);
    // A group's own name brings all of it.
    await tester.enterText(find.byType(TextField), categoryIconGroups[1].$1);
    await tester.pumpAndSettle();
    expect(find.text(categoryIconGroups[1].$2.first.$2), findsOneWidget);
    // Its ✕ brings the pills back.
    await tester.tap(
      find.descendant(
        of: find.byType(TextField),
        matching: find.byType(IconButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(shown(), greaterThan(10));
    await tester.tapAt(const Offset(180, 20));
    await tester.pumpAndSettle();
    expect(closed, [null]);
  });

  testWidgets('large text takes fewer to a row and spills nothing', (
    tester,
  ) async {
    await open(tester, scale: 2);
    expect(tester.takeException(), isNull);
    expect(shown(), greaterThan(4));
  });
}
