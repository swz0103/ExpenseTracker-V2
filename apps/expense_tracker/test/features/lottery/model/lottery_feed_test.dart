import 'dart:async';
import 'dart:io';

import 'package:core/foundation_values.dart' show YearMonth;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/lottery/model/lottery_feed.dart';
import 'package:expense_tracker/src/features/lottery/model/lottery_numbers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/ledger_lottery.dart';

import '../../../baseline/baseline_ledger.dart';
import '../../../support/lottery.dart';

void main() {
  final autumn = DrawPeriod(YearMonth(2026, 9));

  Entry bought(String id, DateTime date, String note, {int amount = 100}) =>
      Entry(
        id: id,
        date: date,
        type: EntryType.expense,
        amount: amount,
        account: 'cash',
        category: '飲食',
        note: note,
      );

  Ledger book(List<Entry> entries, {DateTime? today}) =>
      ledgerOf(today: today ?? day(2026, 12, 22), entries: entries);

  bool wanted(LotteryFeed feed, Ledger ledger) =>
      feed.wanted(ledger.entries, ledger.today);

  group('the invoices of a period', () {
    test('those of its two months whose note holds a whole number', () {
      final ledger = book([
        bought('a', day(2026, 8, 31), '便當\n發票 AA00000001'),
        bought('b', day(2026, 9, 1), '便當\n發票 AA00000002'),
        bought('c', day(2026, 10, 31), '發票 AA00000003'),
        bought('d', day(2026, 11, 1), '發票 AA00000004'),
        bought('e', day(2026, 9, 5), '發票 弄丟了'),
        bought('f', day(2026, 9, 6), '發票 AA0000000'),
        bought('g', day(2026, 9, 7), '便當'),
      ]);
      expect(
        [
          for (final i in lotteryInvoices(ledger.entries, autumn, ledger.today))
            i.number,
        ],
        ['AA00000003', 'AA00000002'],
      );
    });

    test('one made out to a business is left out: it wins nothing', () {
      final ledger = book([
        bought('a', day(2026, 9, 1), '文具 發票 AA00000001 · 買方有統編'),
        bought('b', day(2026, 9, 2), '文具 發票 AA00000002'),
      ]);
      expect(
        [
          for (final i in lotteryInvoices(ledger.entries, autumn, ledger.today))
            i.number,
        ],
        ['AA00000002'],
      );
    });

    test('one still to come is not there yet', () {
      final ledger = book([
        bought('a', day(2026, 9, 9), '發票 AA00000001'),
        bought('b', day(2026, 9, 11), '發票 AA00000002'),
      ], today: day(2026, 9, 10));
      expect(
        [
          for (final i in lotteryInvoices(ledger.entries, autumn, ledger.today))
            i.number,
        ],
        ['AA00000001'],
      );
    });
  });

  group('looked for by themselves', () {
    final one = [bought('a', day(2026, 9, 9), '發票 AA00000001')];

    test('while the book holds an invoice for the last draw and its numbers '
        'are not here', () {
      final feed = LotteryFeed(LotteryNumbers());
      expect(wanted(feed, book(one)), isTrue);
      expect(wanted(feed, book(const [])), isFalse);
      // Before the draw the last one is that of the months before.
      expect(wanted(feed, book(one, today: day(2026, 11, 24))), isFalse);
      expect(wanted(feed, book(one, today: day(2026, 11, 25))), isTrue);
    });

    test("those typed in are looked for still, the ministry's not", () {
      WinningNumbers numbers({required bool typed}) => WinningNumbers(
        special: '11111111',
        grand: '22222222',
        first: const ['33333333'],
        typed: typed,
      );
      final kept = LotteryNumbers()..keep({autumn: numbers(typed: true)});
      final feed = LotteryFeed(kept);
      expect(wanted(feed, book(one)), isTrue);
      kept.keep({autumn: numbers(typed: false)});
      expect(wanted(feed, book(one)), isFalse);
    });
  });

  group('the download', () {
    late DateTime now;
    late FakeLotteryPort port;
    late LotteryFeed feed;

    setUp(() {
      now = DateTime.utc(2026, 12, 22, 9);
      port = FakeLotteryPort(feedOf(autumn));
      feed = LotteryFeed(LotteryNumbers(), port: port, clock: () => now);
    });
    tearDown(() => feed.dispose());

    test('keeps what it reads', () async {
      port.gate = Completer<void>();
      final running = feed.refresh();
      expect(feed.busy, isTrue);
      port.gate!.complete();
      await running;
      expect(feed.busy, isFalse);
      expect(feed.problem, isNull);
      expect(feed.numbers[autumn]?.first, hasLength(3));
    });

    test('is tried again an hour later, or when asked for outright', () async {
      port.error = const SocketException('no network');
      await feed.refresh();
      expect(feed.problem, isNotNull);
      await feed.refresh();
      expect(port.asked, 1);
      await feed.refresh(force: true);
      expect(port.asked, 2);
      now = now.add(LotteryFeed.tryAgainAfter);
      port.error = null;
      await feed.refresh();
      expect(port.asked, 3);
      expect(feed.problem, isNull);
    });

    test('a file with no numbers in it says so and changes nothing', () async {
      await feed.refresh();
      port.answer = '<html>系統維護中</html>';
      await feed.refresh(force: true);
      expect(feed.problem, '財政部的檔案讀不出號碼，可以自己輸入');
      expect(feed.numbers[autumn], isNotNull);
    });

    test('without a way to it there is nothing to download', () async {
      final none = LotteryFeed(LotteryNumbers());
      expect(none.canFetch, isFalse);
      expect(feed.canFetch, isTrue);
      await none.refresh(force: true);
      expect((none.busy, none.problem), (false, null));
      none.dispose();
    });
  });
}
