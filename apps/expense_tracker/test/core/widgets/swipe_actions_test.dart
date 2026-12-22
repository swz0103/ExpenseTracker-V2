import 'package:design/haptics.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/widgets/swipe_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A row slid open shows its buttons; with a full action, slid on past
/// the line it ticks once and, let go there, runs that action (H1).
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

  Future<void> row(WidgetTester tester, {bool full = true}) {
    final delete = SwipeAction(Words.delete, AppColors.danger, () => deleted++);
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: SwipeActions(
                actions: [
                  SwipeAction(Words.edit, AppColors.accent, () => edited++),
                  delete,
                ],
                full: full ? delete : null,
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
  }

  testWidgets('a short slide opens the buttons and deletes nothing', (
    tester,
  ) async {
    await row(tester);
    await tester.drag(find.byType(SwipeActions), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(find.text(Words.edit), findsOneWidget);
    expect(find.text(Words.releaseToDelete), findsNothing);
    expect(deleted, 0);
    expect(ticks, isEmpty);
  });

  testWidgets('past the line it ticks once, says 放開就刪除, and a let-go '
      'deletes', (tester) async {
    await row(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(SwipeActions)),
    );
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump();
    }
    expect(find.text(Words.releaseToDelete), findsOneWidget);
    expect(ticks, hasLength(1));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(deleted, 1);
    expect(edited, 0);
    // Shut again: a delete the book refuses leaves the row as it was.
    expect(find.text(Words.edit), findsNothing);
  });

  testWidgets('back short of the line, it ticks again and only opens', (
    tester,
  ) async {
    await row(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(SwipeActions)),
    );
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump();
    }
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();
    }
    expect(find.text(Words.releaseToDelete), findsNothing);
    expect(ticks, hasLength(2));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(deleted, 0);
    expect(find.text(Words.edit), findsOneWidget);
  });

  testWidgets('without a full action a row slides no further than its '
      'buttons', (tester) async {
    await row(tester, full: false);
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
    expect(find.text(Words.releaseToDelete), findsNothing);
    expect(deleted, 0);
  });
}
