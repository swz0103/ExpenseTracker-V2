import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/feature/captures_looks.dart';

import '../support/screen.dart';

void main() {
  test('an amount as it is written and said, dots while hidden', () {
    final book = FakeBook();
    final frame = FakeFrame(book);
    final scope = scopeOf(book, frame: frame);
    expect((scope.spent(1200), scope.money(1200)), ('−1,200', '1,200'));
    expect(scope.spoken(1200), contains('1,200'));
    frame.amountsHidden = true;
    for (final told in [
      scope.spent(1200),
      scope.money(1200),
      scope.spoken(1200),
    ]) {
      expect(told, isNot(contains('1,200')));
    }
  });

  test('the pages are told of the book and of the access', () {
    final book = FakeBook([captureOf('a')]);
    final access = FakeAccess();
    var told = 0;
    scopeOf(book, access: access).changes.addListener(() => told++);
    book.ignore(['a']);
    access.on = true;
    expect(told, 2);
  });

  group('a change', () {
    Future<List<bool>> tell(
      WidgetTester tester,
      CapturesScope scope,
      VoidCallback? Function() change,
    ) async {
      final went = <bool>[];
      await onScreen(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => went.add(scope.tell(context, '做好了', change)),
            child: const Text('做'),
          ),
        ),
      );
      await tester.tap(find.text('做'));
      await tester.pumpAndSettle();
      return went;
    }

    testWidgets('is told with 復原', (tester) async {
      var back = 0;
      final went = await tell(
        tester,
        scopeOf(FakeBook()),
        () =>
            () => back++,
      );
      expect(went, [true]);
      expect(find.text('做好了'), findsOneWidget);
      await tester.tap(find.text('復原'));
      expect(back, 1);
    });

    testWidgets('that changed nothing, or was refused, is not', (tester) async {
      expect(await tell(tester, scopeOf(FakeBook()), () => null), [false]);
      expect(find.text('做好了'), findsNothing);
      final refusing = scopeOf(FakeBook(), refused: true);
      expect(await tell(tester, refusing, () => () {}), [false]);
      expect(find.text('做好了'), findsNothing);
    });
  });
}
