import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/feature/next_draw.dart';

import '../support/screen.dart';

void main() {
  testWidgets('the draw to come: its day, and what there is for it', (
    tester,
  ) async {
    var taps = 0;
    Future<void> show(FakeBook book, {bool hidden = false}) {
      final scope = scopeOf(book, FakeFrame()..amountsHidden = hidden);
      return onCard(
        tester,
        NextDraw(
          scope: scope,
          check: scope.checkOf(autumn.next),
          onTap: () => taps++,
        ),
      );
    }

    await show(FakeBook(const []));
    expect(find.text('還沒有發票'), findsOneWidget);
    await tester.tap(find.byType(NextDraw));
    expect(taps, 1);

    final book = FakeBook([
      bought('BB00000001', month: 11, amount: 1500),
      bought('BB00000002', month: 12, amount: 20),
    ]);
    await show(book);
    expect(find.text('已收集 2 張 · 共 1,520'), findsOneWidget);
    await show(book, hidden: true);
    expect(find.text('已收集 2 張 · 共 ••••'), findsOneWidget);
  });
}
