import 'dart:io';
import 'dart:math';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

/// How the book behaves as it grows, on the real encrypted store. Slow, so
/// it only runs when asked for: `BENCH=1 flutter test test/scenarios/ledger/scale_bench_test.dart`.
/// The times are printed, one line per size. What the book reads back is
/// checked, and each step is held under a loose ceiling that only a step
/// gone badly wrong passes; the tight timing gates are in `test/perf`.
void main() {
  final asked = Platform.environment['BENCH'] != null;
  final today = DateTime.utc(2026, 10, 4);
  const names = ['居家生活', '飲食日常', '交通通勤', '購物休閒', '訂閱服務', '其他支出'];
  const shops = ['便當店', '捷運', '房東', '電影院', '咖啡', '超市', '加油站'];

  List<Entry> make(int count) {
    final r = Random(1);
    return [
      for (var i = 0; i < count; i++)
        Entry(
          id: 'e$i',
          date: today.subtract(Duration(days: r.nextInt(365 * 5))),
          type: r.nextInt(8) == 0 ? EntryType.income : EntryType.expense,
          amount: 30 + r.nextInt(2000),
          account: 'a${r.nextInt(3)}',
          category: names[r.nextInt(names.length)],
          merchant: shops[r.nextInt(shops.length)],
          tags: [if (r.nextInt(4) == 0) '家用'],
          note: r.nextInt(5) == 0 ? '備註 $i' : '',
        ),
    ];
  }

  Future<int> time(Future<void> Function() body) async {
    final watch = Stopwatch()..start();
    await body();
    return watch.elapsedMicroseconds;
  }

  String ms(int us) => (us / 1000).toStringAsFixed(1).padLeft(8);

  for (final count in [10000, 50000, 100000]) {
    test(
      'a book of $count entries',
      () async {
        final directory = Directory.systemTemp.createTempSync('bench-');
        addTearDown(() => directory.deleteSync(recursive: true));
        final file = File('${directory.path}/ledger.db');
        final key = StorageKey.random();
        final clock = FixedClock(UtcInstant(DateTime.utc(2026, 10, 4, 4)));

        var store = EncryptedDatabase.open(file, key);
        var ledger = await SqlLedgerDataSource(store, clock: clock).load();
        final entries = make(count);
        ledger.entryCommands.addAll(
          entries,
          accounts: [
            for (var i = 0; i < 3; i++)
              Account('a$i', '帳戶$i', AccountKind.bank, 100000),
          ],
        );
        final writeAll = await time(() => ledger.settled);
        store.close();

        late Ledger loaded;
        final open = await time(() async {
          store = EncryptedDatabase.open(file, key);
          loaded = await SqlLedgerDataSource(store, clock: clock).load();
        });
        ledger = loaded;

        expect(ledger.entries.all, hasLength(count));

        final firstMonth = await time(
          () async => ledger.entries.inMonth(2026, 10),
        );
        final spendYear = await time(
          () async => ledger.reportService.spendingBetween(
            DateTime.utc(2026, 1, 1),
            DateTime.utc(2026, 12, 31),
          ),
        );
        final balance = await time(
          () async => ledger.balanceService.balance('a0'),
        );
        final netWorth = await time(
          () async => ledger.balanceService.netWorthAt(today),
        );
        final search1 = await time(
          () async => ledger.entryQueryService.search('便當'),
        );
        final search2 = await time(
          () async => ledger.entryQueryService.search('便當店'),
        );
        final stats = await time(
          () async => ledger.reportService.merchantStats,
        );

        // What recording one entry costs the screen: the call itself, then the
        // first queries that follow (the caches are thrown away).
        final add = await time(() async {
          ledger.entryCommands.add(
            Entry(
              id: 'one',
              date: today,
              type: EntryType.expense,
              amount: 120,
              account: 'a0',
              category: '飲食日常',
              merchant: '便當店',
            ),
          );
        });
        final afterMonth = await time(
          () async => ledger.entries.inMonth(2026, 10),
        );
        final afterDay = await time(() async => ledger.entries.onDay(today));
        final afterSum = await time(
          () async => ledger.reportService.expense(2026, 10),
        );
        final afterBalance = await time(
          () async => ledger.balanceService.balance('a0'),
        );
        final afterId = await time(() async => ledger.entries.byId('one'));
        final edit = await time(() async {
          ledger.categoryCommands.updateCategory(
            '飲食日常',
            ledger.category('飲食日常').copyWith(name: '吃飯'),
          );
        });
        final renamed = ledger.entries.all
            .where((e) => e.category == '吃飯')
            .length;
        store.close();

        // What the book read back and worked out, against the entries made.
        final made = [...entries, ledger.entries.byId('one')!];
        expect(ledger.entries.all, hasLength(count + 1));
        // The made entries in 飲食日常, and the one added: all now 吃飯.
        expect(renamed, entries.where((e) => e.category == '飲食日常').length + 1);
        expect(
          ledger.balanceService.balance('a0'),
          100000 +
              made
                  .where((e) => e.account == 'a0')
                  .fold(
                    0,
                    (sum, e) =>
                        sum +
                        (e.type == EntryType.income ? e.amount : -e.amount),
                  ),
        );
        expect(
          ledger.entryQueryService.search('便當店'),
          hasLength(made.where((e) => e.merchant == '便當店').length),
        );
        // Loose ceilings: minutes for the whole store, seconds for a read.
        expect(
          writeAll + open,
          lessThan(const Duration(minutes: 5).inMicroseconds),
        );
        for (final (name, us) in [
          ('month', firstMonth),
          ('year', spendYear),
          ('balance', balance),
          ('netWorth', netWorth),
          ('search', search1 + search2),
          ('merchantStats', stats),
          ('add', add),
          ('rename', edit),
        ]) {
          expect(
            us,
            lessThan(const Duration(seconds: 30).inMicroseconds),
            reason: name,
          );
        }

        // ignore: avoid_print
        print(
          'N=${count.toString().padLeft(6)}  '
          'writeAll ${ms(writeAll)}  open ${ms(open)}  '
          'month ${ms(firstMonth)}  year ${ms(spendYear)}  '
          'balance ${ms(balance)}  netWorth ${ms(netWorth)}  '
          'search ${ms(search1)}/${ms(search2)}  merchantStats ${ms(stats)}  '
          'add ${ms(add)}  then: month ${ms(afterMonth)} day ${ms(afterDay)} '
          'sum ${ms(afterSum)} balance ${ms(afterBalance)} id ${ms(afterId)}  '
          'rename ${ms(edit)}  (ms) renamed=$renamed',
        );
      },
      skip: asked ? false : 'BENCH=1 to run',
      timeout: const Timeout(Duration(minutes: 10)),
    );
  }
}
