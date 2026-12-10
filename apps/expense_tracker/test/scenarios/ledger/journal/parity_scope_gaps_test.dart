import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_keeper.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_batch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';

import '../../../baseline/baseline_ledger.dart';
import '../../../core/ledger/journal/posted_book.dart';

/// Review 126: what the check after a save compares must not leave out
/// what the whole check (and the check before WP4-F) found. In each case
/// the journal has drifted before the save, in what the save touched
/// before it was made; the check after the save is to find it.
void main() {
  final today = day(2026, 10, 4);

  ({JournalKeeper keeper, MemoryPostingStore store, void Function() bump})
  keeperOf(Ledger ledger) {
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
    return (keeper: keeper, store: store, bump: () => revision++);
  }

  Future<Parity> whole(Ledger ledger, JournalKeeper keeper) =>
      checkParity(today: figuresOf(ledger), reader: keeper.reader);

  /// Opened and in parity, then [id]'s postings lost from the journal.
  Future<({JournalKeeper keeper, MemoryPostingStore store})> drifted(
    Ledger ledger,
    String id,
  ) async {
    final k = keeperOf(ledger);
    k.keeper.open(ledger);
    await k.keeper.settled;
    expect(k.keeper.lastParity, isA<InParity>());
    k.store.transaction(() => k.store.remove(IntentId(id)));
    k.bump();
    return (keeper: k.keeper, store: k.store);
  }

  /// [batch] kept: the check after it finds the drift the whole check
  /// finds.
  Future<void> keptThenFound(
    Ledger ledger,
    JournalKeeper keeper,
    WriteBatch batch,
  ) async {
    keeper.kept(batch);
    await keeper.settled;
    expect(await whole(ledger, keeper), isA<OutOfParity>());
    expect(keeper.lastParity, isA<OutOfParity>());
  }

  Entry dividend(String id, DateTime on, int amount, String to, String code) =>
      entryOf(
        id,
        on,
        EntryType.dividend,
        amount,
        to,
        holding: code,
        category: '股息收入',
      );

  Ledger stockBook({List<Entry> more = const []}) => ledgerOf(
    today: today,
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 500000),
      Account('cash', '現金', AccountKind.cash, 0),
    ],
    categories: [
      Category('股息收入', 'dividend', 0xFF000000, id: 'c-div', income: true),
      Category('飲食', 'food', 0xFF111111),
    ],
    entries: [
      entryOf(
        'b1',
        day(2026, 9, 1),
        EntryType.buy,
        60000,
        'bank',
        holding: '2330',
        shares: 100,
      ),
      dividend('d1', day(2026, 9, 10), 400, 'cash', '2330'),
      dividend('d2', day(2026, 10, 1), 500, 'bank', '2330'),
      ...more,
    ],
  );

  test('MED-1: a cash dividend taken away: its stock is compared after the '
      'save, though no holding posting tells its code', () async {
    final ledger = stockBook();
    final k = await drifted(ledger, 'd1');
    ledger.entryCommands.remove('d2');
    await keptThenFound(
      ledger,
      k.keeper,
      WriteBatch(dropped: [(Collection.entry, 'd2')]),
    );
  });

  test('MED-1: a dividend moved to another stock: the stock it left is '
      'compared', () async {
    final ledger = stockBook();
    final k = await drifted(ledger, 'd1');
    final moved = dividend('d2', day(2026, 10, 1), 500, 'bank', '0050');
    ledger.entryCommands.remove('d2');
    ledger.entryCommands.add(moved);
    await keptThenFound(ledger, k.keeper, WriteBatch(entries: [moved]));
  });

  test('MED-1: an old oversold sale taken away: the stock it was of is '
      'compared, though it posts nothing on that stock', () async {
    // Sold more than was held: kept as an older version kept it, posted
    // against the book's own account, not on 2330.
    final ledger = stockBook(
      more: [
        entryOf(
          'over',
          day(2026, 10, 2),
          EntryType.sell,
          90000,
          'bank',
          holding: '2330',
          shares: 500,
        ),
      ],
    );
    final k = await drifted(ledger, 'd1');
    expect([
      for (final p in k.store.postingsOfIntent(const IntentId('over')))
        p.account.value,
    ], isNot(contains(startsWith('asset:holding'))));
    ledger.entryCommands.remove('over');
    await keptThenFound(
      ledger,
      k.keeper,
      WriteBatch(dropped: [(Collection.entry, 'over')]),
    );
  });

  Ledger plainBook(int count) => ledgerOf(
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

  test('MED-2: the newest entry of an account taken away: its balance is '
      'still compared on that day', () async {
    final ledger = plainBook(40);
    final k = await drifted(ledger, 'e10');
    ledger.entryCommands.remove('e0');
    await keptThenFound(
      ledger,
      k.keeper,
      WriteBatch(dropped: [(Collection.entry, 'e0')]),
    );
  });

  test('LOW-1: more than 64 entries moved to another account: the account '
      'they left is compared', () async {
    final ledger = plainBook(200);
    // The bank loses a posting of one it keeps (e198, not moved).
    final k = await drifted(ledger, 'e198');
    final picked = [
      for (var i = 0; i < 140; i += 2) ledger.entries.byId('e$i')!,
    ];
    expect(ledger.entryCommands.moveToAccount(picked, 'cash'), 70);
    await keptThenFound(
      ledger,
      k.keeper,
      WriteBatch(entries: [for (final e in picked) ledger.entries.byId(e.id)!]),
    );
  });

  test('LOW-1: more than 64 entries new to the journal (an import) are '
      'still compared alone', () async {
    final ledger = plainBook(10);
    final k = keeperOf(ledger);
    k.keeper.open(ledger);
    await k.keeper.settled;
    final added = [
      for (var i = 0; i < 70; i++)
        entryOf(
          'n$i',
          today.subtract(Duration(days: i)),
          EntryType.expense,
          5,
          'cash',
          category: '飲食',
        ),
    ];
    ledger.entryCommands.addAll(added);
    k.bump();
    k.keeper.kept(WriteBatch(entries: added));
    await k.keeper.settled;
    final after = k.keeper.lastParity!;
    expect(after, isA<InParity>());
    final all = await whole(ledger, k.keeper);
    expect(after.figures, lessThan(all.figures), reason: 'not the whole');
  });
}
