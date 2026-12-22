@Tags(['timing'])
library;

import 'dart:io';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/held.dart';
import '../support/timing_gate.dart';
import '../support/trade_book.dart';

/// 淨資產走勢 (D209, roadmap stage 4) reads the net worth of many days at
/// once: each month's end over ten years (全部) and each day of the last
/// month (1月). Before its page is built, this gate holds what that costs
/// after an ordinary save, at 100,000 entries against 3,600, on the
/// trade books (twenty stocks traded over three years): the running
/// balances and the holdings already kept by day answer each point, so
/// a save works out again only what it touched, not the whole book per
/// point. The least of [gateTries] runs, as a ratio so it holds on any
/// machine; with `BENCH=1` the figures are printed.
void main() {
  final bench = Platform.environment['BENCH'] != null;

  /// The days the page reads: each month's end of ten years, then each
  /// day of the last 31, oldest first.
  List<DateTime> trendDays(DateTime today) => [
    for (var m = 119; m >= 1; m--)
      DateTime.utc(today.year, today.month - m + 1, 0),
    for (var d = 30; d >= 0; d--) today.subtract(Duration(days: d)),
  ];

  Future<int> afterSave(Ledger ledger, int serial) async {
    final days = trendDays(ledger.today);
    for (final day in days) {
      ledger.balanceService.netWorthAt(day);
    }
    ledger.entryCommands.add(
      Entry(
        id: 'trend$serial',
        date: ledger.today,
        type: EntryType.expense,
        amount: 50,
        account: 'bank',
        category: '飲食',
      ),
    );
    final watch = Stopwatch()..start();
    for (final day in days) {
      ledger.balanceService.netWorthAt(day);
    }
    return watch.elapsedMicroseconds;
  }

  test('the net worth of a trend after a save costs about the same at '
      '100,000 entries as at 3,600', () async {
    final big = tradeBook();
    final small = tradeBook(size: 3600);
    var serial = 0;
    // Warmed once each, then the least of the runs.
    await afterSave(big, serial++);
    await afterSave(small, serial++);
    await timingGate('net_worth_trend', () async {
      final at100k = await leastOf(gateTries, () => afterSave(big, serial++));
      final at3600 = await leastOf(gateTries, () => afterSave(small, serial++));
      if (bench) {
        // ignore: avoid_print
        print('trend after a save: 100,000 $at100k µs, 3,600 $at3600 µs');
      }
      return Bounded({
        'the trend at 100,000 ($at100k µs) of 3,600 ($at3600 µs)': Bound.under(
          at100k / at3600,
          4,
        ),
      });
    });
  }, timeout: const Timeout(Duration(minutes: 5)));
}
