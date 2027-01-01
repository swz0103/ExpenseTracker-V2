import 'package:core/foundation_values.dart' show YearMonth;
import 'package:expense_tracker/src/app/demo/seed_lottery.dart';
import 'package:expense_tracker/src/app/ledger_lottery.dart';
import 'package:expense_tracker/src/core/ledger/app_holidays.dart';
import 'package:expense_tracker/src/features/lottery/model/lottery_feed.dart';
import 'package:expense_tracker/src/features/lottery/model/lottery_numbers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/ledger_lottery.dart';

import '../support/lottery.dart';

/// 發票對獎 reads the app's own book, and the numbers kept beside it.
void main() {
  final summer = DrawPeriod(YearMonth(2026, 7));

  test('the demo\'s invoices held against its numbers: 五獎 and 六獎', () {
    final numbers = LotteryNumbers()..keep(demoNumbers());
    final book = LedgerLottery(previewLedger(), LotteryFeed(numbers));
    final check = PeriodCheck(
      summer,
      book.invoicesIn(summer),
      book.numbersOf(summer),
    );
    expect(
      [for (final w in check.wins) (w.invoice.number, w.prize)],
      [('CD77531397', Prize.fifth), ('CF20485835', Prize.sixth)],
    );
    expect(check.lost, hasLength(3));
    expect(book.invoicesIn(summer.next), hasLength(3));
    expect(book.earliest, summer.previous);
    expect(book.canFetch, isFalse);
    // The same days off as a card payment is moved past.
    expect(book.holidays, same(AppHolidays.office));
  });

  test(
    'a page hears of the download as it goes, and of numbers typed',
    () async {
      final feed = LotteryFeed(
        LotteryNumbers(),
        port: FakeLotteryPort(feedOf(summer)),
      );
      final book = LedgerLottery(previewLedger(), feed);
      final heard = <(bool, bool)>[];
      book.changes.addListener(
        () => heard.add((book.fetching, book.numbersOf(summer) != null)),
      );
      expect(book.canFetch, isTrue);
      await book.fetch();
      expect(heard.first, (true, false));
      expect(heard.last, (false, true));
      expect(book.problem, isNull);

      heard.clear();
      book.type(
        summer.previous,
        WinningNumbers(
          special: '11111111',
          grand: '22222222',
          first: const ['33333333'],
          typed: true,
        ),
      );
      expect(heard, [(false, true)]);
      expect(book.numbersOf(summer.previous)?.typed, isTrue);
      feed.dispose();
    },
  );
}
