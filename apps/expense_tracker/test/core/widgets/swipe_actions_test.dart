import 'package:design/haptics.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/widgets/swipe_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A row slid open shows its buttons, and slides no further however long
/// the slide.
void main() {
  late List<HapticKind> ticks;
  late int deleted;
  late int edited;

  final played = Haptics.perform;
  setUp(() {
    ticks = [];
    deleted = 0;
    edited = 0;
    Haptics.perform = ticks.add;
  });
  tearDown(() => Haptics.perform = played);

  Future<void> row(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 400,
            child: SwipeActions(
              actions: [
                SwipeAction(Words.edit, AppColors.accent, () => edited++),
                SwipeAction(Words.delete, AppColors.danger, () => deleted++),
              ],
              child: const SizedBox(
                height: 56,
                width: double.infinity,
                child: Text('早餐'),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('a short slide opens the buttons and deletes nothing', (
    tester,
  ) async {
    await row(tester);
    await tester.drag(find.byType(SwipeActions), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(find.text(Words.edit), findsOneWidget);
    expect(deleted, 0);
    expect(ticks, isEmpty);
  });

  testWidgets('a row slides no further than its buttons, and a long slide '
      'let go only opens them (A56, G08)', (tester) async {
    await row(tester);
    final left = tester.getTopLeft(find.text('早餐')).dx;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(SwipeActions)),
    );
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump();
    }
    expect(
      left - tester.getTopLeft(find.text('早餐')).dx,
      2 * SwipeActions.buttonWidth,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text(Words.edit), findsOneWidget);
    expect(deleted, 0);
    expect(ticks, isEmpty);
  });
}
