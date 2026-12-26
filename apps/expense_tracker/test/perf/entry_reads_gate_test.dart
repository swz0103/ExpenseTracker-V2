import 'dart:io';
import 'dart:math';

import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';
import '../support/period.dart';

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

  /// The steps between frames that follow the first screen, the book mapped
  /// for the pages to come among them.
  Future<void> steps(WidgetTester tester) async {
    for (var i = 0; i < 200; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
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
    await steps(tester);
    final (y, m) = (ledger.today.year, ledger.today.month - 1);
    final month = ledger.entries.inMonth(y, m).length;
    final back = await reads('上個月 ($month entries)', () async {
      await turnPeriod(tester, -1);
    });
    // Before review 148: 25,192, the month's sums worked out again by each
    // section that shows one (nine passes over the month).
    expect(back, lessThanOrEqualTo(month * _lastMonth));
  });

  testWidgets('預算 › 選月份 counts each month once', (tester) async {
    final ledger = large();
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['更多', '預算管理']);
    final picked = await reads('預算 選月份', () => go(tester, ['2026 年 10 月']));
    // Before review 148: 101,724, the spending of each month worked out
    // again by the whole budget and by each month's budget.
    expect(picked, lessThanOrEqualTo(_monthPicker));
  });

  testWidgets('更多 maps the book once, between frames, and not again for a '
      'category added or an account renamed', (tester) async {
    final ledger = large();
    final n = ledger.entries.length;
    // The first screen, then the steps between frames that follow it.
    final shown = await reads('總覽 and the steps after it', () async {
      await show(tester, 360, 1, height: 800, book: ledger);
      await steps(tester);
    });
    expect(shown, greaterThan(n), reason: 'the book mapped between frames');
    final more = await reads('更多 opened', () => go(tester, ['更多']));
    // Before review 148: every entry mapped as 更多 opened (200,896 of
    // the reads).
    expect(more, lessThanOrEqualTo(_moreOpened));
    await go(tester, ['首頁']);
    ledger.categoryCommands.addCategory(Category('寵物', 'other', 0xFF5B8DB0));
    final card = ledger.accounts.all.first;
    ledger.accountCommands.updateAccount(card.copyWith(name: '改名'));
    final again = await reads(
      '更多 after a category added and an account renamed',
      () => go(tester, ['更多']),
    );
    // Before review 148: the whole book mapped again (200,898 reads).
    expect(again, lessThanOrEqualTo(_moreAgain));
  });

  /// One spending entry saved today, as 記一筆 does.
  var saved = 0;
  void save(Ledger ledger) => ledger.entryCommands.add(
    Entry(
      id: 'saved${saved++}',
      date: ledger.today,
      type: EntryType.expense,
      amount: 120,
      account: ledger.accounts.all.first.id,
      category: ledger.categories.forEntries(income: false).first.name,
      merchant: '店1',
    ),
  );

  testWidgets('記一筆 after a save counts this month again, not 90 days', (
    tester,
  ) async {
    final ledger = large();
    final today = ledger.today;
    for (final tab in [
      <String>[],
      ['收入'],
      ['轉帳'],
    ]) {
      await show(tester, 360, 1, height: 800, book: ledger);
      await go(tester, ['~記一筆', ...tab]);
    }
    for (final tab in [
      <String>[],
      ['收入'],
      ['轉帳'],
    ]) {
      save(ledger);
      final month = ledger.entries.inMonth(today.year, today.month).length;
      await show(tester, 360, 1, height: 800, book: ledger);
      final after = await reads(
        '記一筆 ${tab.join()} after a save ($month entries this month)',
        () => go(tester, ['~記一筆', ...tab]),
      );
      // Before review 152 (R152-2): 35,987, 56,790 and 53,678, what was
      // usual worked out again over 90 days, a pass for each tab.
      expect(after, lessThanOrEqualTo(month * _composeAfterSave));
    }
  });

  testWidgets('標籤 after a save sums the tag of this month again', (
    tester,
  ) async {
    final ledger = large();
    final today = ledger.today;
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['更多', '標籤與商家']);
    save(ledger);
    final month = ledger.entries.inMonth(today.year, today.month);
    final tagged = month.where((e) => e.tags.isNotEmpty).length;
    await show(tester, 360, 1, height: 800, book: ledger);
    final after = await reads(
      '標籤 after a save ($tagged tagged of ${month.length} entries this '
      'month)',
      () => go(tester, ['更多', '標籤與商家']),
    );
    // Before review 152 (R152-3): 58,352, the latest tag's every entry
    // summed again for its card. The page's merchant card sums this
    // month's spending again too, a read an entry: the month's entries
    // are in the limit, so it holds late in a month as well.
    expect(
      after,
      lessThanOrEqualTo(tagged * _tagsAfterSave + month.length + 500),
    );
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

/// The most reads 更多 opened may take once the book is mapped between
/// frames: its tags and balances, worked out on first ask (measured
/// 53,834), none to map the book.
const _moreOpened = 60000;

/// The most reads 更多 opened again may take after a category added and
/// an account renamed: none of the book mapped again (measured 3).
const _moreAgain = 100;

/// The most reads 記一筆 (each tab) may take after a save, an entry of
/// this month: what is usual counted again for this month alone, and
/// since its account row (2026-12-21) when each account was last used,
/// a pass of this month too (measured 2.33 passes).
const _composeAfterSave = 3;

/// The most reads 標籤 may take after a save, a tagged entry of this
/// month (and one an entry of the month, and 500 more): the tag's card
/// summed again for this month, and the merchant card's month.
const _tagsAfterSave = 4;
