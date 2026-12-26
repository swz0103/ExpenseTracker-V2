import 'package:design/feedback.dart';
import 'package:design/keys.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 復原 (confirmation level 1): a change that can be put back is not
/// asked about; its note counts down the seconds it stays, and can offer
/// a second button, such as 再記一筆.
void main() {
  Future<void> open(
    WidgetTester tester,
    void Function(BuildContext context) show,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => show(context),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
  }

  testWidgets('the note counts down beside 復原 and goes by itself', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester, (c) => showUndo(c, '已刪除 早餐', () {}));
    expect(find.text('已刪除 早餐'), findsOneWidget);
    expect(find.text(Words.undo), findsOneWidget);
    expect(find.text(' · 5'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(' · 4'), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(Keys.snack(Words.undo))).label,
      Words.undoLeft(4),
    );
    await tester.pump(const Duration(seconds: undoSeconds));
    await tester.pumpAndSettle();
    expect(find.text('已刪除 早餐'), findsNothing);
    semantics.dispose();
  });

  testWidgets('復原 runs once and takes the note away', (tester) async {
    var undone = 0;
    await open(tester, (c) => showUndo(c, '已刪除 早餐', () => undone++));
    await tester.tap(find.byKey(Keys.snack(Words.undo)));
    await tester.pumpAndSettle();
    expect(undone, 1);
    expect(find.text('已刪除 早餐'), findsNothing);
  });

  testWidgets('復原 can be pressed with a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    var undone = 0;
    await open(tester, (c) => showUndo(c, '已刪除 早餐', () => undone++));
    tester.semantics.tap(find.semantics.byLabel(Words.undoLeft(undoSeconds)));
    await tester.pumpAndSettle();
    expect(undone, 1);
    expect(find.text('已刪除 早餐'), findsNothing);
    semantics.dispose();
  });

  testWidgets('a second button stands before 復原 and runs its own', (
    tester,
  ) async {
    var again = 0;
    var undone = 0;
    await open(
      tester,
      (c) => showUndo(
        c,
        '已記下 早餐',
        () => undone++,
        again: '再記一筆',
        onAgain: () => again++,
      ),
    );
    final more = tester.getCenter(find.byKey(Keys.snack('再記一筆')));
    final back = tester.getCenter(find.byKey(Keys.snack(Words.undo)));
    expect(more.dx, lessThan(back.dx));
    await tester.tap(find.byKey(Keys.snack('再記一筆')));
    await tester.pumpAndSettle();
    expect((again, undone), (1, 0));
    expect(find.text('已記下 早餐'), findsNothing);
  });

  testWidgets('one that waits comes after the note showing', (tester) async {
    await open(tester, (c) {
      showNote(c, '已入帳 1 筆');
      showUndo(c, '刷卡自動入帳 2 筆', () {}, waits: true);
    });
    expect(find.text('已入帳 1 筆'), findsOneWidget);
    expect(find.text('刷卡自動入帳 2 筆'), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('已入帳 1 筆'), findsNothing);
    expect(find.text('刷卡自動入帳 2 筆'), findsOneWidget);
  });

  testWidgets('each button is at least 48 dp', (tester) async {
    await open(
      tester,
      (c) => showUndo(c, '已記下', () {}, again: '再記一筆', onAgain: () {}),
    );
    for (final name in ['再記一筆', Words.undo]) {
      final size = tester.getSize(find.byKey(Keys.snack(name)));
      expect(size.height, greaterThanOrEqualTo(48), reason: name);
      expect(size.width, greaterThanOrEqualTo(48), reason: name);
    }
  });

  testWidgets('a sheet ends over the phone\'s bar at the bottom, and the '
      'shade beside it is read as what a tap does (A56, G02, G32)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.reset);
    var under = -1.0;
    await open(tester, (context) {
      showSheet<void>(context, (context) {
        under = MediaQuery.paddingOf(context).bottom;
        return const SizedBox(
          height: 100,
          width: double.infinity,
          child: Text('foot', key: ValueKey('foot')),
        );
      });
    });
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.byKey(const ValueKey('foot'))).dy,
      lessThanOrEqualTo(700 - 24),
    );
    expect(under, 0, reason: 'left once, not twice');
    expect(
      find.bySemanticsLabel(
        const DefaultMaterialLocalizations().modalBarrierDismissLabel,
      ),
      findsOneWidget,
    );
  });
}
