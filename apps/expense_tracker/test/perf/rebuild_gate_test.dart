import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';

/// How much of 總覽 is built again after a change: counted, not timed, so
/// the same on every machine and every run, and kept by CI on each
/// change. A change that makes a screen build more than it did fails
/// here; one that makes it build less lowers the number. The time the
/// same frames take is measured on a phone (integration_test/bench_test)
/// and by `BENCH=1 flutter test test/perf/rebuild_bench_test.dart`.
void main() {
  /// The most widgets built again after each change, as measured.
  // An entry or the amounts shown build one more since 1.5: 總覽's notice
  // of bills to pay follows the book, and is an empty box while none is due.
  // A budget builds 79 since PERF (was 153): the page's title and month
  // follow the entries, not the whole ledger; 78 since WP-o, whose share
  // beside the budget's bar is one box, not a row of three (so 874, not
  // 876, for an entry or the amounts too). The amounts hidden build 850
  // since R140-3: 投資行情 draws no bars then, as they told the moves.
  // An entry builds 867 and the amounts 843 since 首頁 (2026-12-21): no
  // 其中股息 under the balance. A budget, an entry and the amounts build
  // 33 more (111, 900, 876) since 首頁's three cards (2026-12-21):
  // 投資今日 sits in the same row as 還能花, and the row chooses three
  // across or two by all three. An entry and the amounts build 596
  // since 今天 lists the day's records as rows (2026-12-21), not cards.
  // Each builds 3 more since the three cards stand in one row at every
  // usual size (2026-12-22): a name and its day are a line each.
  // An entry and the amounts build one more since 月結回顧 (2026-12-22):
  // its way in follows the book, and is an empty box after the month's
  // third day. Two fewer since 收入 and 支出 stand beside their figures
  // on the balance card (2026-12-23).
  // An entry and the amounts build 549 since 首頁 ends at 今天
  // (2026-12-25): the sections under it are chosen, not shown at first.
  const most = {'nothing': 0, 'a budget': 114, 'an entry': 549, 'amounts': 549};

  // The app's own fonts, as on a phone: 總覽's cards of figures choose
  // their layout by how wide the figures are (`FigureFit`, at every text
  // size since review 140), and the test font's square glyphs would make
  // the demo's 14,481 too wide for its card, a layout no phone shows.
  setUpAll(loadFonts);

  testWidgets('a change builds no more of 總覽 than it did', (tester) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, height: 800, book: ledger);
    await tester.pumpAndSettle();

    Future<int> built(void Function() change) async {
      var count = 0;
      debugOnRebuildDirtyWidget = (_, _) => count++;
      try {
        change();
        await tester.pumpAndSettle();
      } finally {
        debugOnRebuildDirtyWidget = null;
      }
      return count;
    }

    final found = {
      'nothing': await built(() {}),
      'a budget': await built(
        () => ledger.budgetCommands.setBudget(allSpending, 33333),
      ),
      'an entry': await built(
        () => ledger.entryCommands.add(
          Entry(
            id: 'gate',
            date: ledger.today,
            type: EntryType.expense,
            amount: 50,
            account: ledger.accounts.main,
            category: ledger.categories.forEntries(income: false).first.name,
          ),
        ),
      ),
      'amounts': await built(ledger.amounts.toggle),
    };
    for (final MapEntry(key: change, value: count) in found.entries) {
      final limit = most[change]!;
      expect(
        count,
        lessThanOrEqualTo(limit),
        reason: 'after $change, $count widgets built again; it was $limit',
      );
      expect(
        count,
        limit,
        reason: 'after $change, fewer now: lower its number to $count',
      );
    }
    // The undo note's timer.
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });
}
