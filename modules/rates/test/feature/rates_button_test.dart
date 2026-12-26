import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';
import 'package:ledger_rates/src/feature/rates_button.dart';
import 'package:ledger_rates/src/feature/rates_scope.dart';
import 'package:shell/book.dart';

import '../support/screen.dart';

void main() {
  testWidgets('what the currency last looked at is worth, once there are '
      'rates', (tester) async {
    final opened = <PageKey>[];
    final book = FakeBook(days: RateDays(const []));
    await onCard(
      tester,
      RatesButton(MoreContext(book: FakeFrame(), open: opened.add), book, book),
    );
    expect(find.text('換算外幣'), findsOneWidget);
    // The rates come while it is on screen.
    book
      ..days = weekOfRates()
      ..changed();
    await tester.pump();
    expect(find.text('日圓 0.1980'), findsOneWidget);
    book.ask(const Exchange(code: 'USD'));
    await tester.pump();
    expect(find.text('美元 32.32'), findsOneWidget);
    await tester.tap(find.text('匯率'));
    expect(opened, [RatesPages.rates]);
  });
}
