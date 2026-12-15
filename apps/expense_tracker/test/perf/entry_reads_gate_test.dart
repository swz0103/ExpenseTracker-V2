import 'dart:io';
import 'dart:math';

import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';

/// How many times an entry's date or amount is read ([EntryReads]) for
/// what a person does first on a large book: counted, not timed, so the
/// same on every machine and every run (review 148). On the demo book
/// with 100,000 entries more, over three years. With `BENCH=1` the
/// counts are printed.
void main() {
  final bench = Platform.environment['BENCH'] != null;

  /// The demo book with [size] entries more, written in date order up to
  /// today, as review 148's probe had it.
  Ledger large() {
    final ledger = demoLedger();
    final r = Random(3);
    final today = ledger.today;
    final spend = [
      for (final c in ledger.categories.forEntries(income: false)) c.name,
    ];
    final accounts = [
      for (final a in ledger.accounts.all)
        if (!a.kind.isDebt) a.id,
    ];
    ledger.entryCommands.addAll([
      for (var i = 0; i < size; i++)
        Entry(
          id: 'b$i',
          date: today.subtract(Duration(days: (size - i) * 1095 ~/ size)),
          type: EntryType.expense,
          amount: 40 + i * 37 % 900,
          account: accounts[i % accounts.length],
          category: spend[i % spend.length],
          merchant: '店${r.nextInt(300)}',
          note: i.isEven ? '午餐' : '',
          tags: i % 7 == 0 ? const ['家用'] : const [],
        ),
    ]);
    return ledger;
  }

  Future<int> reads(String what, Future<void> Function() run) async {
    EntryReads.reset();
    await run();
    final count = EntryReads.count;
    // ignore: avoid_print
    if (bench) print('$what: $count reads');
    return count;
  }

  testWidgets('the first 總覽 of a large book reads each entry about once', (
    tester,
  ) async {
    final ledger = large();
    final n = ledger.entries.length;
    final first = await reads(
      'first 總覽 ($n entries)',
      () => show(tester, 360, 1, height: 800, book: ledger),
    );
    // Before review 148: 2,116,562 (21 an entry), most of them the month
    // index's sort and a look at every entry for the first day.
    expect(first, lessThanOrEqualTo(n * _firstOverview));
  });

  testWidgets('上個月 on 總覽 counts the month once', (tester) async {
    final ledger = large();
    await show(tester, 360, 1, height: 800, book: ledger);
    final (y, m) = (ledger.today.year, ledger.today.month - 1);
    final month = ledger.entries.inMonth(y, m).length;
    final back = await reads('上個月 ($month entries)', () async {
      await tester.tap(find.byTooltip('上個月').first);
      await tester.pumpAndSettle();
    });
    // Before review 148: 25,192, the month's sums worked out again by each
    // section that shows one (nine passes over the month).
    expect(back, lessThanOrEqualTo(month * _lastMonth));
  });

  testWidgets('預算 › 選月份 counts each month once', (tester) async {
    final ledger = large();
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['更多', '預算管理']);
    final picked = await reads('預算 選月份', () => go(tester, ['10 月']));
    // Before review 148: 101,724, the spending of each month worked out
    // again by the whole budget and by each month's budget.
    expect(picked, lessThanOrEqualTo(_monthPicker));
  });
}

/// The entries added to the demo book.
const size = 100000;

/// The most reads an entry the first 總覽 may take: its date once for the
/// month index, and what this month's figures read.
const _firstOverview = 1.2;

/// The most reads an entry of last month 上個月 may take: its amount once
/// for the month's three sums (one a spending entry), and the day by day
/// spending 每日 reads of the month (about 1.2). Measured 2.16.
const _lastMonth = 2.5;

/// The most reads 選月份 may take: the spending of each of the nine months
/// it lists summed once, about 2,780 entries each. Measured 25,077.
const _monthPicker = 30000;
