import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/feature/lottery_button.dart';
import 'package:shell/book.dart';

import '../support/screen.dart';

void main() {
  testWidgets('what the last draw brought, or when the next one is', (
    tester,
  ) async {
    final opened = <PageKey>[];
    Future<FakeBook> show(FakeBook book, {bool hidden = false}) async {
      await onCard(
        tester,
        LotteryButton(
          MoreContext(
            book: FakeFrame()..amountsHidden = hidden,
            open: opened.add,
          ),
          book,
          book,
        ),
      );
      return book;
    }

    final book = await show(FakeBook(autumnEntries, numbers: {}));
    expect(find.text('1/25 開獎'), findsOneWidget);
    // The numbers come while it is on screen.
    book.numbers[autumn] = autumnNumbers;
    book.changed();
    await tester.pump();
    expect(find.text('中了 1,200'), findsOneWidget);
    await tester.tap(find.text('發票對獎'));
    expect(opened, [const PageKey('lottery.lottery')]);

    await show(FakeBook(autumnEntries), hidden: true);
    expect(find.text('中了 ••••'), findsOneWidget);
    await show(FakeBook([bought('AC55555555')]));
    expect(find.text('1/25 開獎'), findsOneWidget);
  });
}
