import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_keeper.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_batch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';

import '../../../baseline/baseline_ledger.dart';
import '../../../core/ledger/journal/posted_book.dart';

/// PRF-01 and PRF-02: what the check after a save compares is what the
/// save touched, from the first day it touched on, read without a pass
/// over every entry; and an account's running balance worked out cold is
/// built in slices.
void main() {
  final today = day(2026, 10, 4);
  int ymd(DateTime d) => Day.of(BusinessDate.of(d)).ymd;

  /// [count] entries on the bank and the cash, one a day back from today.
  Ledger book(int count) => ledgerOf(
    today: today,
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 1000),
      Account('cash', '現金', AccountKind.cash, 500),
    ],
    categories: [Category('飲食', 'food', 0xFF111111)],
    entries: [
      for (var i = 0; i < count; i++)
        entryOf(
          'e$i',
          today.subtract(Duration(days: i)),
          EntryType.expense,
          10 + i,
          i.isEven ? 'bank' : 'cash',
          category: '飲食',
        ),
    ],
  );

  test(
    'a scope from a day on compares the balances of its accounts on '
    'the days from then alone, and catches a difference among them',
    () async {
      final ledger = book(200);
      final b = await post(ledger);
      final whole = await checkParity(
        today: figuresOf(ledger),
        reader: b.reader,
      );
      expect(whole, isA<InParity>());
      final since = ymd(today.subtract(const Duration(days: 5)));
      final ParityScope scope = (
        accounts: {'bank'},
        months: {Day.of(BusinessDate.of(today)).monthKey},
        codes: const {},
        since: since,
      );
      final scoped = await checkParity(
        today: figuresOf(ledger),
        reader: b.reader,
        scope: scope,
      );
      expect(scoped, isA<InParity>());
      // The bank's days from five days back: 0, 2 and 4 days back. The
      // whole check compares the 200 days of both accounts and more.
      final balances = scoped.figures - (await _figuresBut(ledger, b, scope));
      expect(balances, 3);
      expect(whole.figures, greaterThan(200));

      // A posting of the bank taken away within the scope's days is caught.
      expect(b.journal.delete(const IntentId('e2')), isA<Written>());
      final caught = await checkParity(
        today: figuresOf(ledger),
        reader: b.reader,
        scope: scope,
      );
      expect(
        (caught as OutOfParity).differences.map((d) => (d.figure, d.subject)),
        contains((Figure.balance, 'bank')),
      );
    },
  );

  test(
    'PRF-02: an account\'s running balance worked out cold is built a '
    'slice at a time, and kept only when nothing changed meanwhile',
    () async {
      final ledger = book(1000);
      final balances = ledger.balanceService;
      var offered = 0;
      await balances.prepareRunning(['bank'], () async => offered++);
      // 500 entries on the bank, of 1,000 the index hands it: a pause
      // offered every 64 entries of the bank's.
      expect(offered, greaterThanOrEqualTo(500 ~/ 64));
      final kept = book(1000).balanceService;
      for (final d in [0, 7, 400, 999]) {
        final on = today.subtract(Duration(days: d));
        expect(
          balances.balanceThrough('bank', on),
          kept.balanceThrough('bank', on),
        );
      }

      // A change kept while it is built: what was built is let go, and the
      // balance read after is the book's as it is.
      final other = book(1000);
      var changed = false;
      await other.balanceService.prepareRunning(['cash'], () async {
        if (changed) return;
        changed = true;
        other.entryCommands.add(
          entryOf(
            'late',
            today,
            EntryType.expense,
            5000,
            'cash',
            category: '飲食',
          ),
        );
      });
      expect(
        other.balanceService.balanceThrough('cash', today),
        kept.balanceThrough('cash', today) - 5000,
      );
    },
  );

  test('PRF-01: the check after a save compares what it touched from its '
      'day on, whatever the size of the book; a difference there is '
      'caught', () async {
    final ledger = book(2000);
    var revision = 0;
    final store = MemoryPostingStore();
    final keeper = JournalKeeper(
      store: store,
      revision: () => revision,
      entrySeqs: () => {
        for (final (i, e) in ledger.entries.all.indexed) e.id: i + 1,
      },
      recordOf: (id) => switch (ledger.entries.byId(id)) {
        final e? => (entry: e, seq: ledger.entries.orderOf(id) + 1),
        null => null,
      },
      isOpen: () => true,
    );
    keeper.open(ledger);
    await keeper.settled;
    final opened = keeper.lastParity!;
    expect(opened, isA<InParity>());
    expect(opened.figures, greaterThan(2000));

    Future<Parity> save(Entry e, {bool drop = false}) async {
      revision++;
      if (drop) {
        ledger.entryCommands.remove(e.id);
        keeper.kept(WriteBatch(dropped: [(Collection.entry, e.id)]));
      } else {
        ledger.entryCommands.add(e);
        keeper.kept(WriteBatch(entries: [e]));
      }
      await keeper.settled;
      return keeper.lastParity!;
    }

    final lunch = entryOf(
      'lunch',
      today.subtract(const Duration(days: 1)),
      EntryType.expense,
      120,
      'bank',
      category: '飲食',
    );
    final saved = await save(lunch);
    expect(saved, isA<InParity>());
    // The bank's two days (yesterday and today), its month, the sum of
    // every currency: not the 2,000 days of the book.
    expect(saved.figures, lessThan(20));

    // An entry taken away is known from its postings: its account and
    // day, not everything.
    final gone = await save(ledger.entries.byId('e40')!, drop: true);
    expect(gone, isA<InParity>());
    expect(gone.figures, lessThan(80));

    // A posting of the bank the journal lost after the day saved on is
    // caught by the check after the save.
    expect(
      store.intent(const IntentId('e0')),
      isNotNull,
      reason: 'today, on the bank',
    );
    store.transaction(() => store.remove(const IntentId('e0')));
    final caught = await save(
      entryOf(
        'tea',
        today.subtract(const Duration(days: 2)),
        EntryType.expense,
        30,
        'bank',
        category: '飲食',
      ),
    );
    expect(
      (caught as OutOfParity).differences.map((d) => (d.figure, d.subject)),
      contains((Figure.balance, 'bank')),
    );
  });
}

/// The figures [scope] compares other than balances: the same check of
/// a scope with no accounts.
Future<int> _figuresBut(Ledger ledger, PostedBook b, ParityScope scope) async {
  final none = await checkParity(
    today: figuresOf(ledger),
    reader: b.reader,
    scope: (
      accounts: const {},
      months: scope.months,
      codes: scope.codes,
      since: scope.since,
    ),
  );
  return none.figures;
}
